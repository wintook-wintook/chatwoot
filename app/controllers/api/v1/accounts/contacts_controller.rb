class Api::V1::Accounts::ContactsController < Api::V1::Accounts::BaseController
  include Sift
  include ContactsOwnScope
  sort_on :email, type: :string
  sort_on :name, internal_name: :order_on_name, type: :scope, scope_params: [:direction]
  sort_on :phone_number, type: :string
  sort_on :last_activity_at, internal_name: :order_on_last_activity_at, type: :scope, scope_params: [:direction]
  sort_on :created_at, internal_name: :order_on_created_at, type: :scope, scope_params: [:direction]
  sort_on :company, internal_name: :order_on_company_name, type: :scope, scope_params: [:direction]
  sort_on :city, internal_name: :order_on_city, type: :scope, scope_params: [:direction]
  sort_on :country, internal_name: :order_on_country_name, type: :scope, scope_params: [:direction]

  RESULTS_PER_PAGE = 15

  before_action :check_authorization
  before_action :set_current_page, only: [:index, :active, :search, :filter]
  before_action :fetch_contact, only: [:show, :update, :destroy, :avatar, :contactable_inboxes, :destroy_custom_attributes]
  before_action :set_include_contact_inboxes, only: [:index, :search, :filter]

  def index
    @contacts_count = resolved_contacts.count
    @contacts = fetch_contacts(resolved_contacts)
  end

  def search
    render json: { error: 'Specify search string with parameter q' }, status: :unprocessable_entity if params[:q].blank? && return

    contacts = resolved_contacts.where(
      'name ILIKE :search OR email ILIKE :search OR phone_number ILIKE :search OR contacts.identifier LIKE :search
        OR contacts.additional_attributes->>\'company_name\' ILIKE :search',
      search: "%#{params[:q].strip}%"
    )
    @contacts_count = contacts.count
    @contacts = fetch_contacts(contacts)
  end

  def import
    render json: { error: I18n.t('errors.contacts.import.failed') }, status: :unprocessable_entity and return if params[:import_file].blank?

    ActiveRecord::Base.transaction do
      import = Current.account.data_imports.create!(data_type: 'contacts')
      import.import_file.attach(params[:import_file])
    end

    head :ok
  end

  def export
    column_names = params['column_names']
    filter_params = { :payload => params.permit!['payload'], :label => params.permit!['label'] }
    Account::ContactsExportJob.perform_later(Current.account.id, Current.user.id, column_names, filter_params)
    head :ok, message: I18n.t('errors.contacts.export.success')
  end

  # returns online contacts
  def active
    contacts = Current.account.contacts.where(id: ::OnlineStatusTracker
                  .get_available_contact_ids(Current.account.id))
    @contacts_count = contacts.count
    @contacts = contacts.page(@current_page)
  end

  def show; end

  def filter
    result = ::Contacts::FilterService.new(Current.account, Current.user, params.permit!).perform
    contacts = result[:contacts]
    @contacts_count = result[:count]
    # Con Clientes en «solo lo suyo», los filtros tampoco traen contactos de otros (ContactsOwnScope, 2026-12-15).
    if access_grant.own?(:clients)
      contacts = own_contacts_only(contacts)
      @contacts_count = contacts.count
    end
    # Campaña con Vendedor IA: sin los de listas frías en cuarentena (salvo que los pidan).
    unless params[:list_prospects] == 'true'
      contacts = list_prospects_scope(contacts)
      @contacts_count = contacts.count
    end
    @contacts = fetch_contacts(contacts)
  rescue CustomExceptions::CustomFilter::InvalidAttribute,
         CustomExceptions::CustomFilter::InvalidOperator,
         CustomExceptions::CustomFilter::InvalidValue => e
    render_could_not_create_error(e.message)
  end

  def contactable_inboxes
    @all_contactable_inboxes = Contacts::ContactableInboxesService.new(contact: @contact).get
    @contactable_inboxes = @all_contactable_inboxes.select { |contactable_inbox| policy(contactable_inbox[:inbox]).show? }
  end

  # TODO : refactor this method into dedicated contacts/custom_attributes controller class and routes
  def destroy_custom_attributes
    @contact.custom_attributes = @contact.custom_attributes.excluding(params[:custom_attributes])
    @contact.save!
  end

  def create
    ActiveRecord::Base.transaction do
      @contact = Current.account.contacts.new(permitted_params.except(:avatar_url))
      # Con Clientes en «solo lo suyo» (Vendedor, Técnico, Distribuidor) lo que crea queda suyo: responsable fijo (2026-12-15).
      @contact.owner_id = Current.user.id if access_grant.own?(:clients)
      @contact.save!
      @contact_inbox = build_contact_inbox
      process_avatar_from_url
    end
  rescue ActiveRecord::RecordInvalid => e
    contact_taken?(e.record) ? render_error({ message: I18n.t('access_roles.contact_taken') }, :conflict) : raise
  end

  def update
    @contact.assign_attributes(contact_update_params)
    # 'Channel::TwilioSms', 'Channel::Whatsapp', 'Channel::Sms'
    Contact.transaction do
      @contact.contact_inboxes
              .select { |ci| ci.inbox.channel_type == 'Channel::Whatsapp' }
              .each { |ci| ci.update_attribute(:source_id, @contact.phone_number.delete('+').to_s) } # rubocop:disable Rails/SkipsModelValidations
      @contact.save!
    end
    process_avatar_from_url
  end

  def destroy
    if ::OnlineStatusTracker.get_presence(
      @contact.account.id, 'Contact', @contact.id
    )
      return render_error({ message: I18n.t('contacts.online.delete', contact_name: @contact.name.capitalize) },
                          :unprocessable_entity)
    end

    @contact.destroy!
    head :ok
  rescue ActiveRecord::RecordNotDestroyed
    # Lo suyo pasa a su empresa; si es el único contacto y tiene cotizaciones o mantenimientos, no se borra (2026-12-07).
    render_error({ message: @contact.errors.full_messages.to_sentence }, :unprocessable_entity)
  end

  def avatar
    @contact.avatar.purge if @contact.avatar.attached?
    @contact
  end

  private

  # TODO: Move this to a finder class
  def resolved_contacts
    return @resolved_contacts if @resolved_contacts

    # Plan-Roles-Permisos — con Clientes en «solo lo suyo», solo sus contactos.
    @resolved_contacts = access_grant.contacts(Current.account.contacts).resolved_contacts
    # Campaña con Vendedor IA: los de una lista fría de correo en cuarentena no salen hasta que contestan.
    @resolved_contacts = list_prospects_scope(@resolved_contacts)

    @resolved_contacts = @resolved_contacts.tagged_with(params[:labels], any: true) if params[:labels].present?
    @resolved_contacts
  end

  # list_prospects: 'only' = solo los de listas frías en cuarentena (botón «Prospectos de listas»), 'true' = todos.
  def list_prospects_scope(contacts)
    case params[:list_prospects]
    when 'true' then contacts
    when 'only' then contacts.where(list_quarantine: true)
    else contacts.where(list_quarantine: false)
    end
  end

  def set_current_page
    @current_page = params[:page] || 1
  end

  def fetch_contacts(contacts)
    contacts_with_avatar = filtrate(contacts)
                           .includes([{ avatar_attachment: [:blob] }], :organization, # Plan-Organizaciones: columna de la lista
                                     contact_organizations: :organization) # y con las que también trabaja (2026-12-09)
                           .page(@current_page).per(RESULTS_PER_PAGE)

    return contacts_with_avatar.includes([{ contact_inboxes: [:inbox] }]) if @include_contact_inboxes

    contacts_with_avatar
  end

  def build_contact_inbox
    return if params[:inbox_id].blank?

    inbox = Current.account.inboxes.find(params[:inbox_id])
    ContactInboxBuilder.new(
      contact: @contact,
      inbox: inbox,
      source_id: params[:source_id]
    ).perform
  end

  def permitted_params
    params.permit(:name, :identifier, :email, :phone_number, :avatar, :blocked, :avatar_url, additional_attributes: {}, custom_attributes: {})
  end

  def contact_custom_attributes
    return @contact.custom_attributes.merge(permitted_params[:custom_attributes]) if permitted_params[:custom_attributes]

    @contact.custom_attributes
  end

  def contact_update_params
    # we want the merged custom attributes not the original one
    permitted_params.except(:custom_attributes, :avatar_url).merge({ custom_attributes: contact_custom_attributes })
  end

  def set_include_contact_inboxes
    @include_contact_inboxes = if params[:include_contact_inboxes].present?
                                 params[:include_contact_inboxes] == 'true'
                               else
                                 true
                               end
  end

  def fetch_contact
    @contact = Current.account.contacts.includes(contact_inboxes: [:inbox], contact_organizations: :organization).find(params[:id])
    # Con Clientes en «solo lo suyo», la ficha de otro no abre ni se edita por la URL directa (2026-12-15).
    render_access_denied unless access_grant.contact_visible?(@contact)
  end

  def process_avatar_from_url
    ::Avatar::AvatarFromUrlJob.perform_later(@contact, params[:avatar_url]) if params[:avatar_url].present?
  end

  def render_error(error, error_status)
    render json: error, status: error_status
  end
end
