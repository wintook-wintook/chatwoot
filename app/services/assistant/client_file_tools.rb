# frozen_string_literal: true

# Asistente (Dali) — expediente del cliente (2026-12-10).
#   client_files(contact_id | organization_id | case_id, category, query, from, days) → sus archivos (los que el
#     usuario ve, como la pestaña «Archivos»: ClientFiles::Scope)
#   propose_send_client_file(file_id, conversation_id, message) → tarjeta; al confirmar se manda por su conversación
#     (Assistant::ClientFileRunner) y queda «visible al cliente».
#   propose_add_client_link(url, name, contact_id | organization_id | case_id, category) → tarjeta; al confirmar la liga
#     (un Google Doc, Sheet, archivo de Drive o cualquier página) queda en su expediente (2026-12-11).
# Se incluye en Assistant::Tools.
module Assistant::ClientFileTools
  CLIENT_FILE_READ_TOOLS = %w[client_files].freeze
  CLIENT_FILE_PROPOSAL_TOOLS = %w[propose_send_client_file propose_add_client_link propose_create_client_doc].freeze
  CLIENT_FILES_LIMIT = 15
  SOURCE_LABELS = { 'upload' => 'subido en Archivos', 'portal_upload' => 'su portal', 'portal_task' => 'tarea de su portal',
                    'conversation' => 'conversación', 'work_log' => 'orden de trabajo', 'task_report' => 'reporte',
                    'payment' => 'pago', 'deadline' => 'vencimiento', 'link' => 'liga agregada' }.freeze
  STORAGE_LABELS = { 'drive' => 'en el Google Drive de la empresa', 'link' => 'liga' }.freeze

  def tool_client_files(args)
    files = client_files_filtered(client_files_of(args), args)
    refs = files.includes(*ClientFiles::Json.includes).recent_first.limit(CLIENT_FILES_LIMIT).map { |file| client_file_ref(file) }
    files_now.concat(refs.map { |ref| { 'id' => ref[:id], 'name' => ref[:name] } }) # «mándale ese» en el siguiente turno
    { files: refs, total: files.count, page: 'pestaña «Archivos» del caso, el contacto o la organización' }
  end

  def files_now = @files_now ||= []

  def prepare_send_client_file(args)
    raise ArgumentError, 'No tienes permiso para escribir en Conversaciones.' unless @grant.writable?(:conversations)

    file = client_file_scope.visible.find(args['file_id'])
    contact = client_file_contact(file)
    conversation = client_file_conversation(contact, args['conversation_id'])
    message = args['message'].to_s.strip.presence || "Te comparto «#{file.name}»."
    [{ 'file_id' => file.id, 'conversation_id' => conversation.display_id, 'message' => message.first(1000) },
     { 'rows' => [['FILE', file.name], ['CLIENT', client_name(contact)], ['INBOX', conversation.inbox&.name]].select(&:last) }]
  end

  def client_file_scope = ClientFiles::Scope.new(@account, @grant)

  private

  def client_file_contact(file)
    contact = file.contact || file.case_ticket&.contact || file.organization&.main_contact
    contact || raise(ArgumentError, 'Ese archivo no es de un contacto al que se le pueda mandar.')
  end

  # La que dijo o la más reciente del cliente; en WhatsApp, con la ventana de 24 h abierta.
  def client_file_conversation(contact, display_id)
    conversation = display_id.present? ? find_conversation(display_id) : latest_client_conversation(contact)
    raise ArgumentError, "#{client_name(contact)} no tiene una conversación tuya por donde mandarlo." unless conversation
    raise ArgumentError, closed_window_message(conversation) unless conversation.can_reply?

    conversation
  end

  # Del cliente que dijo el usuario (Assistant::ClientChecks): 2026-12-10, sin buscarlo el modelo mandaba un id inventado.
  def client_files_of(args)
    scope = client_file_scope
    return scope.for_case(cases.find(args['case_id'])) if args['case_id'].present?
    return scope.for_contact(said_contact(args['contact_id'])) if args['contact_id'].present?
    return scope.for_organization(said_organization(args['organization_id'])) if args['organization_id'].present?

    raise ArgumentError, 'Dime de qué cliente (búscalo con search y pasa contact_id, organization_id o case_id).'
  end

  def said_contact(id)
    contact = contacts.find(id)
    client_said!(contact)
    clients_now << { 'id' => contact.id, 'name' => client_name(contact) }
    contact
  end

  def said_organization(id)
    org = organizations.find(id)
    organization_said!(org)
    org
  end

  def client_files_filtered(files, args)
    files = files.where(category_id: client_file_categories(args['category'])) if args['category'].present?
    files = files.where('client_files.name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(args['query'].to_s)}%") if args['query'].present?
    files = files.where(direction: args['from']) if ClientFile::DIRECTIONS.include?(args['from'])
    files = files.where(occurred_at: args['days'].to_i.days.ago..) if args['days'].to_i.positive?
    files
  end

  def client_file_categories(name)
    @account.crm_lookups.file_category.where('name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(name.to_s)}%").select(:id)
  end

  def client_file_ref(file)
    { id: file.id, name: file.name, category: file.category&.name || 'sin clasificar',
      sent_by: file.direction == 'client' ? 'el cliente' : 'nosotros (el equipo)',
      source: SOURCE_LABELS[file.source], date: file.occurred_at.in_time_zone(@zone).to_date.iso8601, case: file.case_ticket&.folio,
      visible_to_client: file.visible_to_client, where: STORAGE_LABELS[file.storage] }.compact
  end

  # La conversación más reciente del cliente que el usuario ve y de una bandeja de la que es miembro (abierta primero).
  def latest_client_conversation(contact)
    scope = @grant.conversations(@account.conversations).where(contact_id: contact.id)
    candidates = scope.where(status: %i[open pending]).order(last_activity_at: :desc).limit(5).to_a +
                 scope.order(last_activity_at: :desc).limit(5).to_a
    candidates.uniq.find { |conversation| !conversation.internal? && inbox_member?(conversation) }
  end
end
