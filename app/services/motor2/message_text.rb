# frozen_string_literal: true

# Motor 2.0 — el texto de un mensaje del cliente como lo lee el agente: lo que escribió, el texto de sus
# documentos (ContactTrackings::AttachmentText: PDF, Excel, Word) y, solo en el 2.0, lo que dice su nota
# de voz y lo que muestra su imagen (Motor2::MediaReader). Lo usa Motor2::Prompt.history.
# En correo, lo que escribió sin el correo citado debajo (Motor2::QuoteStrip).
module Motor2::MessageText
  # La imagen puesta en un correo de campaña (TrackingCampaigns::EmailFiles): por su nombre, no su dirección.
  OWN_IMAGE = %r{!\[([^\]]*)\]\([^)]*/rails/active_storage/[^)]*\)}

  module_function

  def call(message)
    base = ContactTrackings::AttachmentText.message_text(message)
    return base.to_s.gsub(OWN_IMAGE, '(imagen: \1)') unless message.incoming?

    base = without_quote(message, base)

    media = message.attachments.filter_map { |attachment| Motor2::MediaReader.read(message.account, attachment) }
    [base.presence, *media].compact.join("\n\n")
  end

  # Solo lo escrito: los textos de los documentos (que van después) se quedan. Si todo era cita, queda lo de antes.
  def without_quote(message, base)
    content = message.content.to_s.strip
    return base unless content.present? && message.inbox&.email? && base.start_with?(content)

    clean = Motor2::QuoteStrip.call(content)
    clean.present? ? "#{clean}#{base[content.length..]}" : base
  end
end
