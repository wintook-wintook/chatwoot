# frozen_string_literal: true

# ================================================================================
# proyecto@solicitudes — «¿SON DOS GRÚAS?»: EL RESUMEN DE SUS SERVICIOS (conv. 398/401, 07/10/2026)
# ================================================================================
# «no entendí, ¿son dos grúas?» caía en la agenda general («¿Qué tipo necesitas?»). Si el cliente
# pregunta por SUS servicios y hay casos abiertos, se contesta con cada uno: qué es, dónde, cuándo,
# en qué estado y en qué unidad, y lo que le falta. Sin IA.
# Una pregunta de catálogo («¿qué tipos de grúas manejan?») no entra: tiene que hablar de lo suyo.
# nil = no es una pregunta de estado o no hay servicios: el turno sigue.
# ================================================================================

class ContactTrackings::ServiceRequests::Status
  ABOUT_RE = /gr[uú]as?|servicios?|unidad(?:es)?|casos?|citas?|apart|agend|equipos?/i
  OWN_RE = /no\s+entend|\b(?:mis|tengo|llevo|qued[oó]|quedaron|me\s+(?:apartaste|agendaste|diste)|c[oó]mo\s+(?:va|van)|
            son\s+(?:dos|tres|cuatro|\d+)|cu[aá]nt[oa]s\s+(?:son|tengo|llevo|me))\b/xi
  STATES = { 'apartado' => '📌 apartado', 'esperando_pago' => '💳 esperando pago', 'confirmado' => '✅ confirmado' }.freeze

  def self.asked?(text)
    texto = text.to_s
    texto.match?(OWN_RE) && texto.match?(ABOUT_RE) && (texto.include?('?') || texto.match?(/no\s+entend/i))
  end

  def initialize(message:, timezone:, conversation: nil)
    @message = message
    @timezone = timezone
    @conversation = conversation || message&.conversation
  end

  def call
    return nil unless self.class.asked?(@message.content)

    casos = ContactTrackings::ServiceRequests::Registry.open_cases(@conversation).to_a
    return nil if casos.empty?

    total = casos.one? ? '1 servicio' : "#{casos.size} servicios"
    ["Tienes #{total}:", casos.map { |caso| line(caso) }.join("\n"), closing(casos)].compact.join("\n\n")
  end

  # 03/12/2026 (conv. 72): «¿qué día quedó mi cita?» en la ruta de la agenda decía «no tengo ninguna
  # cita agendada», porque esa agenda solo ve la cita del seguimiento y no las tareas de @solicitudes.
  # Lo que ya tiene horario, para el ESTADO DE LA CITA que lee la IA. nil si no hay ninguno.
  def self.booked_text(conversation, timezone)
    casos = ContactTrackings::ServiceRequests::Registry.open_cases(conversation).select { |caso| caso.metadata['meeting_id'].present? }
    return nil if casos.empty?

    estado = new(message: nil, timezone: timezone, conversation: conversation)
    "El contacto tiene estos servicios con horario: #{casos.map { |caso| estado.send(:line, caso) }.join('; ')}."
  end

  private

  def line(caso)
    datos = caso.metadata[ContactTrackings::ServiceRequests::Registry::META_KEY].to_h
    partes = [datos['label'].presence || caso.title, place(datos), when_text(datos, caso), STATES[caso.metadata['estado']], unit(caso)]
    "#{number(caso)} #{partes.compact_blank.join(' · ')} (caso #{caso.folio.presence || caso.id})"
  end

  def closing(casos)
    partes = casos.filter_map { |caso| missing(caso) }
    partes << 'Los apartados quedan en firme cuando me confirmes el servicio.' if casos.any? { |c| c.metadata['estado'] == 'apartado' }
    partes << choose_text(casos)
    partes.compact.presence&.join("\n")
  end

  def choose_text(casos)
    con_oferta = casos.select { |caso| caso.metadata['oferta'].present? }
    "Falta elegir horario de: #{con_oferta.map { |caso| number(caso) }.join(', ')}." if con_oferta.any?
  end

  def missing(caso)
    datos = caso.metadata[ContactTrackings::ServiceRequests::Registry::META_KEY].to_h
    faltan = ContactTrackings::ServiceRequests::Fields.missing_labels(caso)
    faltan << 'la fecha' if datos['date'].blank?
    faltan << 'la hora' if datos['date'].present? && datos['time'].blank? && caso.metadata['meeting_id'].blank?
    "Al #{number(caso)} le falta: #{faltan.join(', ')}." if faltan.any?
  end

  def unit(caso)
    campo = caso.metadata[ContactTrackings::ServiceRequests::Fields::ASSIGNED_KEY]
    campo.present? && caso.metadata['meeting_id'].present? ? caso.custom_attributes[campo].presence : nil
  end

  def place(datos)
    paradas = Array(datos['stops']).pluck('lugar')
    paradas.size > 1 ? "#{paradas.first} → #{paradas.last}" : paradas.first
  end

  # Con horario apartado, el de la tarea (pidió las 20:00 y apartó las 22:00: es a las 22:00).
  def when_text(datos, caso = nil)
    inicio = meeting_start(caso)
    return nil if datos['date'].blank? && inicio.nil?

    fecha, hora = inicio ? [inicio.to_date, inicio.strftime('%H:%M')] : [Date.iso8601(datos['date']), datos['time']]
    dias = ContactTrackings::ServiceRequests::Turn::DAYS
    meses = ContactTrackings::ServiceRequests::Turn::MONTHS
    "#{dias[fecha.wday]} #{fecha.day} #{meses[fecha.month - 1]}#{" #{hora}" if hora}"
  end

  def meeting_start(caso)
    id = caso&.metadata&.dig('meeting_id')
    id && CaseMeeting.find_by(id: id)&.starts_at&.in_time_zone(@timezone)
  end

  def number(caso)
    ContactTrackings::ServiceRequests::Turn.number(caso, @conversation)
  end
end
