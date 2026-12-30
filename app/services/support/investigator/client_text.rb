# Dali investiga en la plática · I3 (docs/dali_investiga_en_la_platica_plan.md): lo que escribió el modelo, ¿se le puede mandar al cliente sin que
# nadie lo lea? Más estricto que Support::Investigator::Draft, que revisa una persona. Ante la duda, no.
#   ClientText.safe(texto) → el texto, o nil
# Una liga, un correo o un teléfono nunca salen de lo que leyó (Redactor los tapa): si vienen, los inventó o se los dictó un mensaje.
module Support::Investigator::ClientText
  MAX = 700
  QUOTED = /«[^»]*»/ # el nombre de una bandeja o una regla puede llevar guion bajo
  CODE_NAME = /(?<![@\w])[a-z0-9]+(?:_[a-z0-9]+)+\b|`/i # @crear_ticket sí: así se escribe en el agente
  DATE = /\b\d{4}-\d{2}-\d{2}\b/
  CONTACT = %r{\b\w+://|\bwww\.|\S@\S+\.\w|\b[\w-]+\.(?:com|mx|net|org|io|co|app|link|info|xyz)\b|\+?\d[\d\s().-]{8,}\d}i
  HIDDEN = /\[(?:oculto|correo|n[uú]mero|rfc)\]/i
  INSIDE = /\b(?:base de datos|c[oó]digo (?:del sistema|fuente)|en el c[oó]digo|la tabla|la columna|investigador|ids?\s*#?\d)/i

  module_function

  def safe(text)
    text = text.to_s.strip
    return if text.empty? || text.length > MAX

    text unless inside?(text) || text.gsub(DATE, '').match?(CONTACT)
  end

  def inside?(text)
    [Support::Investigator::Draft::INTERNAL, HIDDEN, INSIDE].any? { |rule| text.match?(rule) } || text.gsub(QUOTED, '').match?(CODE_NAME)
  end
end
