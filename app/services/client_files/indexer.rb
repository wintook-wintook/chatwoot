# frozen_string_literal: true

# Expediente del cliente — mete al expediente (ClientFile) un archivo que ya está guardado en otro lado, sin copiarlo.
# Lo llama ClientFiles::IndexJob cada vez que se adjunta un archivo a uno de estos (ClientFiles::Hook) y
# ClientFiles::Backfill para los que ya había:
#
#   Attachment (mensaje)  conversación: documentos, imágenes y videos que manda el cliente o una persona del equipo
#                         (no audios, stickers, ubicaciones, ni lo que mandan campañas, bots o automatizaciones);
#                         las notas privadas entran como internas. No entra el chat interno.
#   CaseTaskClientEntry   tarea con el cliente en su portal
#   CaseWorkLog           bitácora de la orden de trabajo
#   TaskReport            evidencias del reporte
#   ClientPayment         comprobante (cliente) o lo que le compartimos para pagar (equipo)
#   ClientDeadline        constancia del vencimiento
#
# El mismo archivo (checksum) del mismo cliente no se repite. force: true (botón «Guardar en el expediente» de la
# conversación) mete también lo que no entra solo (un audio, lo de una campaña).
class ClientFiles::Indexer
  INDEXED = {
    'Attachment' => %w[file], 'CaseTaskClientEntry' => %w[file], 'CaseWorkLog' => %w[file], 'TaskReport' => %w[evidence],
    'ClientPayment' => %w[attachment proof], 'ClientDeadline' => %w[certificate]
  }.freeze
  CONVERSATION_TYPES = %w[image video file].freeze

  def self.indexed?(attachment) = INDEXED[attachment.record_type]&.include?(attachment.name)

  def initialize(storage_attachment, force: false, attrs: {})
    @attachment = storage_attachment
    @force = force
    @attrs = attrs.compact
  end

  # → el ClientFile (nuevo o el que ya estaba) o nil si no entra.
  def call
    existing = ClientFile.find_by(storage_attachment_id: @attachment.id)
    return existing if existing

    context = self.class.indexed?(@attachment) && @attachment.record && send("from_#{@attachment.record_type.underscore}", @attachment.record)
    return nil unless context

    context = context.merge(@attrs)
    duplicate(context) || create(context)
  rescue ActiveRecord::RecordNotUnique
    ClientFile.find_by(storage_attachment_id: @attachment.id)
  end

  private

  def create(context)
    blob = @attachment.blob
    ClientFile.create!(context.merge(account_id: @attachment.record.account_id, storage_attachment_id: @attachment.id, blob_id: blob.id,
                                     checksum: blob.checksum, name: blob.filename.to_s.first(255), occurred_at: @attachment.created_at))
  end

  # Ya está en su expediente (lo mandó por WhatsApp y por correo, o se lo reenviamos): se queda el primero; si el
  # nuevo trae caso y el primero no, se le pone.
  def duplicate(context)
    owner = context[:contact_id] ? { contact_id: context[:contact_id] } : { organization_id: context[:organization_id] }
    found = ClientFile.shown.where(account_id: @attachment.record.account_id, checksum: @attachment.blob.checksum).find_by(owner)
    return nil unless found

    found.update!(case_ticket_id: context[:case_ticket_id]) if found.case_ticket_id.nil? && context[:case_ticket_id]
    found
  end

  def from_attachment(attachment)
    message = attachment.message
    conversation = message&.conversation
    return nil unless client_conversation?(conversation, message)
    return nil unless @force || conversation_file?(attachment, message)

    conversation_context(conversation, message)
  end

  def client_conversation?(conversation, message)
    conversation.present? && conversation.contact.present? && !conversation.internal? && !message.activity?
  end

  def conversation_context(conversation, message)
    contact = conversation.contact
    client = message.incoming?
    { source: 'conversation', direction: client ? 'client' : 'team', contact_id: contact.id, organization_id: contact.organization_id,
      conversation_id: conversation.id, case_ticket_id: ClientFiles::Linker.case_for(conversation)&.id,
      user_id: (message.sender_id if message.sender_type == 'User'), sender_contact_id: (contact.id if client) }
  end

  # Documentos, imágenes y videos; de nosotros, solo lo que mandó una persona (no campañas, bots ni automatizaciones).
  def conversation_file?(attachment, message)
    return false unless CONVERSATION_TYPES.include?(attachment.file_type)
    return true if message.incoming?

    message.outgoing? && message.sender_type == 'User' && message.additional_attributes.to_h['campaign_id'].blank?
  end

  def from_case_task_client_entry(entry)
    ticket = entry.case_ticket
    client = entry.contact_id.present?
    case_context(ticket, 'portal_task', client ? 'client' : 'team', user_id: entry.user_id, sender_contact_id: entry.contact_id)
  end

  def from_case_work_log(log) = case_context(log.case_ticket, 'work_log', 'team', user_id: log.user_id)

  def from_task_report(report)
    ticket = report.case_ticket || report.case_task&.case_ticket
    owner = report_owner(report, ticket)
    return nil unless ticket || owner.values.any?

    { source: 'task_report', direction: 'team', case_ticket_id: ticket&.id, user_id: report.user_id }.merge(owner)
  end

  # El contacto y la organización del reporte o, si no los trae, los de su caso.
  def report_owner(report, ticket)
    contact_id = report.contact_id || ticket&.contact_id
    organization_id = report.organization_id || ticket&.organization_id
    organization_id ||= Contact.find_by(id: contact_id)&.organization_id if contact_id
    { contact_id: contact_id, organization_id: organization_id }
  end

  def from_client_payment(payment)
    client = @attachment.name == 'proof'
    { source: 'payment', direction: client ? 'client' : 'team', contact_id: payment.contact_id,
      organization_id: payment.organization_id || payment.contact&.organization_id, user_id: (payment.user_id unless client),
      sender_contact_id: (payment.contact_id if client) }
  end

  def from_client_deadline(deadline)
    { source: 'deadline', direction: 'team', organization_id: deadline.organization_id, user_id: deadline.user_id }
  end

  def case_context(ticket, source, direction, **extra)
    return nil unless ticket

    { source: source, direction: direction, case_ticket_id: ticket.id, contact_id: ticket.contact_id,
      organization_id: ticket.organization_id || ticket.contact&.organization_id }.merge(extra)
  end
end
