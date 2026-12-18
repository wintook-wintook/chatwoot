# Plan-Organizaciones O1 — prospectos y clientes (empresas o público en general) con sus
# contactos ligados.
#
#   GET    /organizations                 ?q= &stage= &kind= &owner_id= &page=  (+ meta.counts por etapa)
#   GET    /organizations/:id             con sus contactos y la bitácora
#   POST   /organizations                 (contact_id) liga ese contacto al crearla
#   PATCH  /organizations/:id             DELETE /organizations/:id (los contactos quedan sin organización)
#   POST   /organizations/:id/change_stage    (stage) prospecto ↔ cliente
#   POST   /organizations/:id/add_contact     (contact_id)
#   POST   /organizations/:id/remove_contact  (contact_id)
#   GET    /organizations/:id/summary     oportunidades, casos, cotizaciones, contratos y equipos
#   GET    /organizations/suggestions     O4: agrupa los contactos sin organización (vista previa)
#   POST   /organizations/apply_suggestions  (groups) crea o liga lo confirmado
#   GET    /organizations/template        CSV con las columnas · POST /organizations/import (file)
#   GET    /organizations/metrics         O5: ?months= (Informes › Dashboard de clientes)
#   GET    /organizations/change_preview  ?contact_id= qué tiene en su organización y quién puede quedar
#   POST   /organizations/change_contact  «Cambiar de organización» (contact_id, to_organization_id,
#                                         move, replacement_contact_id | new_contact)
#
# Área Clientes. Con «solo lo suyo» se ven las que tiene a su cargo y las de sus contactos.
class Api::V1::Accounts::OrganizationsController < Api::V1::Accounts::BaseController
  require 'csv'

  PER_PAGE = 50
  # hourly_rate: F1.3 · payment_term_id: Catálogos › Condiciones de pago
  # industry_name: el giro por nombre (va al catálogo «Giro», ver Organization#industry_name=).
  FIELDS = %i[name kind tax_id website email_domain industry_name phone_number address owner_id notes hourly_rate payment_term_id
              key legal_name email invoice_email cfdi_use sat_payment_form charge_taxes withholds_taxes credit_limit currency_id
              status suspended_on suspension_reason respect_seller customer_type_id rating_id industry_id origin_id zone_id
              collector_id primary_contact_id].freeze

  include DistributorOrganizationRules

  include UserTimeZone
  around_action :use_user_time_zone, only: %i[metrics]
  before_action :set_organization, except: %i[index create suggestions apply_suggestions template import export metrics
                                              change_preview change_contact]
  before_action :set_contact, only: %i[add_contact remove_contact]
  # Distribuidor (2026-12-03): no convierte a cliente, no importa/exporta ni aplica sugerencias (Distributors).
  before_action :reject_distributor, only: %i[change_stage export import template apply_suggestions]

  def index
    organizations = filtered.includes(*Organizations::Json::LIST_INCLUDES).ordered
    page = [params[:page].to_i, 1].max
    rows = organizations.offset((page - 1) * PER_PAGE).limit(PER_PAGE).to_a
    @contact_counts = Contact.where(organization_id: rows.map(&:id)).group(:organization_id).count
    render json: {
      organizations: rows.map { |org| organization_json(org) },
      meta: { count: organizations.count, page: page, per_page: PER_PAGE, counts: stage_counts }
    }
  end

  def show
    render_organization
  end

  def create
    contact = params[:contact_id].present? ? visible_contacts.find_by(id: params[:contact_id]) : nil
    return render_access_denied if params[:contact_id].present? && contact.nil?

    @organization = new_organization(contact)
    ActiveRecord::Base.transaction do
      @organization.save!
      contact&.update!(organization: @organization)
    end
    render json: { organization: organization_json(@organization, detail: true) }, status: :created
  rescue ActiveRecord::RecordInvalid => e
    render_errors_message(errors_of(e.record))
  end

  def update
    @organization.assign_attributes(organization_params.merge(updated_by: Current.user))
    @organization.save ? render_organization : render_errors_message(errors_of(@organization))
  end

  # Eliminar pide el permiso «Borrar» del rol (además de poder editar Clientes).
  def destroy
    return render_access_denied unless access_grant.can?(:delete)

    @organization.destroy!
    head :no_content
  end

  def suggestions
    render json: { suggestions: suggestions_service.call }
  end

  def apply_suggestions
    groups = params.permit(groups: [:name, :kind, :stage, :email_domain, :existing_organization_id, { contact_ids: [] }])
    render json: suggestions_service.apply(groups[:groups], Current.user)
  end

  def metrics
    render json: Organizations::Metrics.new(scope: scope.where(internal_use: false), months: params[:months] || 6).as_json
  end

  def template
    send_data Organizations::CsvImport::COLUMNS.to_csv, filename: 'organizaciones.csv', type: 'text/csv'
  end

  # Las de la pestaña y búsqueda actuales, con las mismas columnas que acepta «Importar».
  def export
    send_data "\uFEFF#{Organizations::CsvExport.new(filtered).call}", filename: 'organizaciones.csv', type: 'text/csv'
  end

  def import
    return render_errors_message(I18n.t('organizations.import.no_file')) if params[:file].blank?

    rows = CSV.parse(params[:file].read.force_encoding('UTF-8').delete_prefix("\uFEFF"), headers: true)
    render json: Organizations::CsvImport.new(account: Current.account, contacts: visible_contacts, user: Current.user)
                                         .call(rows)
  rescue CSV::MalformedCSVError => e
    render_errors_message(e.message)
  end

  def summary
    render json: Organizations::Summary.new(organization: @organization, grant: access_grant).as_json
  end

  def change_stage
    return render_errors_message(I18n.t('organizations.errors.stage')) unless Organization.stages.key?(params[:stage].to_s)

    crmzeus = Crmzeus::CustomerSync.on_convert(@organization) if params[:stage].to_s == 'customer' # CrmZeus E2
    @organization.change_stage!(params[:stage], Current.user, data: crmzeus || {})
    render_organization(crmzeus_notes: crmzeus&.dig(:crmzeus_notes))
  rescue Crmzeus::Client::Error, ActiveRecord::RecordInvalid => e # CRMZeus no aceptó / cliente ligado no regresa a prospecto
    render_errors_message(e.respond_to?(:record) ? errors_of(e.record) : e.user_message('organizations.errors.crmzeus'))
  end

  # Solo a quien no tiene organización: al que está en otra se le cambia desde su ficha.
  def add_contact
    if @contact.organization_id && @contact.organization_id != @organization.id
      return render_errors_message(I18n.t('organizations.change.use_change', name: @contact.organization.name))
    end

    @contact.update!(organization: @organization)
    render_organization
  end

  def change_preview
    contact = visible_contacts.find(params[:contact_id])
    return render_errors_message(I18n.t('organizations.change.no_organization')) unless contact.organization

    render json: Organizations::ChangeContactOrganization.preview(contact)
  end

  def change_contact
    contact = visible_contacts.find(params[:contact_id])
    Organizations::ChangeContactOrganization.new(contact: contact, user: Current.user, to: target_organization,
                                                 move: ActiveModel::Type::Boolean.new.cast(params[:move]),
                                                 substitute: substitute).call
    render json: { contact_id: contact.id, organization_id: contact.reload.organization_id }
  rescue Organizations::ChangeContactOrganization::Error, ActiveRecord::RecordInvalid => e
    render_errors_message(e.message)
  end

  def remove_contact
    @contact.update!(organization: nil) if @contact.organization_id == @organization.id
    render_organization
  end

  private

  def target_organization
    scope.find(params[:to_organization_id]) if params[:to_organization_id].present?
  end

  # Quién queda en lugar del que se va: uno de la organización o uno nuevo.
  def substitute
    { contact: params[:replacement_contact_id].present? ? visible_contacts.find(params[:replacement_contact_id]) : nil,
      new_contact: params[:new_contact]&.permit(:name, :email, :phone_number) }
  end

  def suggestions_service
    Organizations::Suggestions.new(account: Current.account, contacts: visible_contacts)
  end

  # Desde un contacto toma su empresa escrita (o público en general con su nombre).
  def new_organization(contact)
    organization = if contact
                     Organization.build_for(contact, organization_params.to_h.symbolize_keys)
                   else
                     Current.account.organizations.new(organization_params)
                   end
    distributor_owns(organization)
    organization.created_by = organization.updated_by = Current.user
    organization
  end

  def visible_contacts
    access_grant.contacts(Current.account.contacts)
  end

  def scope
    Organizations::Visible.scope(Current.account, access_grant, Current.user)
  end

  def filtered_without_stage
    organizations = scope.search(params[:q])
    organizations = organizations.where(kind: params[:kind]) if Organization.kinds.key?(params[:kind].to_s)
    organizations = organizations.where(owner_id: params[:owner_id]) if params[:owner_id].present?
    organizations
  end

  def filtered
    organizations = filtered_without_stage
    Organization.stages.key?(params[:stage].to_s) ? organizations.where(stage: params[:stage]) : organizations
  end

  # Cuántas hay en cada etapa con los mismos filtros: las pestañas.
  def stage_counts
    counts = filtered_without_stage.group(:stage).count
    Organization.stages.keys.index_with { |stage| counts[stage] || 0 }.merge('all' => counts.values.sum)
  end

  def set_organization
    @organization = scope.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render json: { error: I18n.t('organizations.errors.not_found') }, status: :not_found
  end

  def set_contact
    @contact = visible_contacts.find_by(id: params[:contact_id])
    render_access_denied unless @contact
  end

  def organization_params
    permitted = params.fetch(:organization, {}).permit(*FIELDS).tap do |fields|
      attributes = params.dig(:organization, :custom_attributes)
      fields[:custom_attributes] = attributes.permit!.to_h if attributes.respond_to?(:permit!)
    end
    distributor_safe(permitted)
  end

  def render_organization(extra = {})
    render json: { organization: organization_json(@organization.reload, detail: true) }.merge(extra.compact)
  end

  def render_errors_message(message)
    render json: { error: message }, status: :unprocessable_entity
  end

  def errors_of(record)
    record.errors.full_messages.join(', ')
  end

  def organization_json(organization, detail: false)
    return Organizations::Json.detail(organization) if detail

    Organizations::Json.item(organization, contacts_count: @contact_counts && @contact_counts[organization.id].to_i)
  end
end
