# frozen_string_literal: true

# Motor 2.0 — lo que el cliente escribió en un correo, sin el correo citado debajo. Los correos que llegan traen la
# cita del nuestro (MailboxHelper#mail_content guarda la respuesta completa): sin quitarla, «Quiero más información»
# con la cita «…responde REGISTRADO…» contaba como que ya se registró (Motor2::Skills::CampaignNotes#keyword_said?).
#
#   Motor2::QuoteStrip.call("Quiero más información\n\nEl lun, 7 dic 2026, Andrés <a@b.mx> escribió:\n> …") → "Quiero más información"
#
# Corta desde lo primero que parezca cita: renglones con «>», «El … escribió:» / «On … wrote:» (también partido en
# dos renglones), «-----Original Message-----», «Mensaje reenviado» o el bloque «De: … / Enviado: … / Para: …» de Outlook.
module Motor2::QuoteStrip
  HEADER = /\A\s*(?:El|On)\s.+(?:escribi[oó]|wrote)\s*:\s*\z/i
  HEADER_START = /\A\s*(?:El|On)\s.+/i
  HEADER_END = /\A\s*.*(?:escribi[oó]|wrote)\s*:\s*\z/i
  SEPARATOR = /\A\s*(?:-{2,}\s*(?:Original Message|Mensaje original|Forwarded message|Mensaje reenviado)\s*-{2,}|_{10,})/i
  FROM_LINE = /\A\s*\*?(?:De|From)\s*:/i
  FROM_NEXT = /\A\s*\*?(?:Enviado|Sent|Fecha|Date|Para|To|Asunto|Subject)\s*:/i

  module_function

  def call(text)
    lines = text.to_s.lines
    cut = lines.each_index.find { |i| quote_start?(lines, i) }
    (cut ? lines.first(cut).join : text.to_s).strip
  end

  def quote_start?(lines, index)
    line = lines[index]
    return true if line.match?(/\A\s*>/) || line.match?(HEADER) || line.match?(SEPARATOR)
    return two_line_header?(line, lines[index + 1]) if line.match?(HEADER_START)

    line.match?(FROM_LINE) && lines[(index + 1)..(index + 3)].to_a.any? { |next_line| next_line.match?(FROM_NEXT) }
  end

  # Gmail parte el encabezado largo: «El lun, 7 dic 2026 a las 10:00, Andrés <a@b.mx>» / «escribió:».
  def two_line_header?(line, next_line)
    next_line.to_s.match?(HEADER_END) && line.match?(/\d/)
  end
end
