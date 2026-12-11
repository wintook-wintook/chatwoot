# frozen_string_literal: true

# Expediente del cliente (2026-12-10) — la pestaña «Archivos» del caso, la organización y el contacto.
#
#   GET    /client_files?case_ticket_id= | contact_id= | organization_id=  [&category_id= (none = sin clasificar)
#          &source= &direction= &q= &page=]  (ClientFiles::Filter)   → { files, total, categories, cases, can_upload }
#   POST   /client_files            (file, case_ticket_id | contact_id | organization_id, category_id, visible_to_client)
#                                    va al Google Drive de la empresa (ClientFiles::Upload); sin Drive conectado, 422
#   POST   /client_files/link       (url, name | drive_file_id | new_kind + name, el mismo destino, category_id,
#                                    visible_to_client); new_kind (document, spreadsheet, presentation) crea el archivo
#                                    vacío en el Drive de la empresa, en la carpeta del cliente o del caso
#   PATCH  /client_files/:id        (category_id, case_ticket_id: moverlo a otro caso del cliente, visible_to_client)
#   DELETE /client_files/:id        lo subido o ligado aquí: se borra del expediente (en Drive se queda; quien lo
#                                    agregó o el Administrador); lo demás se oculta
#   POST   /client_files/from_message (message_id, category_id) «Guardar en el expediente» desde la conversación
#
# Ve lo mismo que en la pantalla (ClientFiles::Scope); cambia quien puede escribir en el caso o en Clientes.
class Api::V1::Accounts::ClientFilesController < Api::V1::Accounts::BaseController
  PER_PAGE = 50

  before_action :set_file, only: %i[update destroy]
  before_action :reject_big_body, only: :create

  def index
    files = ClientFiles::Filter.call(target_scope, params).includes(*ClientFiles::Json.includes).recent_first
    page = [params[:page].to_i, 1].max
    ClientFiles::Backfill.enqueue_once(Current.account)
    render json: { files: files.offset((page - 1) * PER_PAGE).limit(PER_PAGE).map { |file| item(file) }, total: files.count }
      .merge(choices)
  end

  def create
    return render_access_denied unless writable_target?(target)

    file = ClientFiles::Upload.new(account: Current.account, io: params[:file], target: target, user: Current.user,
                                   category_id: params[:category_id], visible_to_client: params[:visible_to_client]).call
    render json: { file: item(file) }, status: :created
  rescue ArgumentError => e
    render json: { message: e.message }, status: :unprocessable_entity
  end

  def link
    return render_access_denied unless writable_target?(target)

    file = ClientFiles::Link.new(account: Current.account, target: target, user: Current.user,
                                 **params.permit(:url, :name, :drive_file_id, :new_kind, :category_id, :visible_to_client).to_h.symbolize_keys).call
    render json: { file: item(file) }, status: :created
  rescue ArgumentError => e
    render json: { message: e.message }, status: :unprocessable_entity
  end

  def update
    return render_access_denied unless writable_file?(@file)

    @file.assign_attributes(update_params)
    return render json: { message: @file.errors.full_messages.join(', ') }, status: :unprocessable_entity unless @file.save

    render json: { file: item(@file) }
  end

  def destroy
    return render_access_denied unless writable_file?(@file)

    if ClientFiles::Json.deletable?(@file, access_grant, Current.user)
      @file.destroy!
    elsif @file.team_added?
      return render_access_denied # lo agregó otro: solo él o el Administrador
    else
      @file.update!(hidden_at: Time.current)
    end
    head :ok
  end

  def from_message
    message = Current.account.messages.find(params[:message_id])
    return render_access_denied unless access_grant.writable?(:clients) && conversation_visible?(message.conversation)

    files = ClientFiles::Filter.from_message(message, category_id: params[:category_id])
    return render json: { message: I18n.t('client_files.errors.nothing_to_save') }, status: :unprocessable_entity if files.empty?

    render json: { files: files.map { |file| item(file.reload) } }
  end

  private

  def scope = @scope ||= ClientFiles::Scope.new(Current.account, access_grant)

  def item(file) = ClientFiles::Json.item(file, grant: access_grant, user: Current.user)

  # El caso, contacto u organización de la pestaña (que el usuario ve).
  def target = @target ||= find_target

  def find_target
    return { case_ticket: visible_cases.find(params[:case_ticket_id]) } if params[:case_ticket_id].present?
    return { contact: scope.contacts.find(params[:contact_id]) } if params[:contact_id].present?
    return { organization: scope.organizations.find(params[:organization_id]) } if params[:organization_id].present?

    raise ActiveRecord::RecordNotFound
  end

  def visible_cases = access_grant.case_tickets(Current.account.case_tickets)

  # Lo que la pestaña ofrece: categorías, los casos del cliente y si puede subir.
  def choices
    { categories: ClientFiles::Categories.for(Current.account).map { |c| ClientFiles::Categories.json(c) },
      cases: client_cases.map { |t| { id: t.id, folio: t.folio, title: t.title } }, can_upload: writable_target?(target),
      drive: drive_choice, rules: { max_mb: UploadRules.max_mb(:document), accept: UploadRules.accept(:document) } }
  end

  # Si la empresa conectó su Drive y si se puede usar el selector de Google («Elegir de Drive»).
  def drive_choice
    connection = Current.account.drive_connection
    { connected: connection.present?, email: connection&.google_email, picker: connection.present? && GoogleDrive::Picker.configured? }
  end

  # Antes de leer el archivo: si anuncia más de lo permitido (más el sobre del formulario), ni se procesa.
  def reject_big_body
    return if request.content_length.to_i <= UploadRules.max_bytes(:document) + 1.megabyte

    render json: { message: I18n.t('upload_rules.too_big', mb: (request.content_length.to_f / 1.megabyte).round(1),
                                                           max: UploadRules.max_mb(:document)) }, status: :payload_too_large
  end

  # Los casos del cliente (para subir a uno o mover un archivo), los que el usuario ve.
  def client_cases
    tickets = visible_cases
    owner = target[:case_ticket] || target[:contact] || target[:organization]
    tickets = if owner.is_a?(Contact) then tickets.where(contact_id: owner.id)
              elsif owner.is_a?(Organization) then tickets.where(organization_id: owner.id).or(tickets.where(contact_id: owner.contacts.select(:id)))
              else
                client_cases_of_case(tickets, owner)
              end
    tickets.order(updated_at: :desc).limit(100)
  end

  def client_cases_of_case(tickets, ticket)
    return tickets.where(id: ticket.id) if ticket.contact_id.nil? && ticket.organization_id.nil?

    by_contact = ticket.contact_id ? tickets.where(contact_id: ticket.contact_id) : tickets.none
    ticket.organization_id ? by_contact.or(tickets.where(organization_id: ticket.organization_id)) : by_contact
  end

  def target_scope
    return scope.for_case(target[:case_ticket]) if target[:case_ticket]
    return scope.for_contact(target[:contact]) if target[:contact]

    scope.for_organization(target[:organization])
  end

  def writable_target?(target)
    return access_grant.case_writable?(target[:case_ticket]) if target[:case_ticket]

    access_grant.writable?(:clients)
  end

  def writable_file?(file)
    return false unless scope.visible.exists?(file.id)

    file.case_ticket ? access_grant.case_writable?(file.case_ticket) : access_grant.writable?(:clients)
  end

  def conversation_visible?(conversation)
    access_grant.conversations(Current.account.conversations).exists?(conversation.id)
  end

  # Moverlo solo a un caso que el usuario ve y que es del mismo cliente.
  def update_params
    attrs = params.permit(:category_id, :visible_to_client).to_h
    attrs['category_id'] = attrs['category_id'].presence if attrs.key?('category_id')
    attrs['case_ticket_id'] = move_to_case if params.key?(:case_ticket_id)
    attrs
  end

  def move_to_case
    return nil if params[:case_ticket_id].blank?

    ticket = visible_cases.find(params[:case_ticket_id])
    same = (@file.contact_id && ticket.contact_id == @file.contact_id) ||
           (@file.organization_id && ticket.organization_id == @file.organization_id)
    raise ActiveRecord::RecordNotFound unless same

    ticket.id
  end

  def set_file
    @file = Current.account.client_files.find(params[:id])
  end
end
