# frozen_string_literal: true

# ================================================================================
# proyecto@solicitudes — EL CLIENTE NOMBRA UNA UNIDAD (03/12/2026, conv. 72 de SSUSA)
# ================================================================================
# «¿El TP-05 no lo tienes disponible?» con un servicio ya apartado en la TP-49: el turno no lo
# entendía y contestaba la base de conocimiento («no tengo información… ¿qué carga necesitas
# mover?»), olvidando la carga que ya había dado. Ahora, si pregunta por la disponibilidad de una
# unidad nombrada con el código de la hoja (letras + número, como las de la hoja: «TP-05», «tp 64»):
#   · no está en la hoja  → «La TP-05 no la tengo en mi lista de unidades.» y lo ya ofrecido sigue
#   · sí está             → los horarios de ESA unidad a la fecha y hora del servicio (Scheduler#plan_unit);
#                           el cliente elige como siempre (Choice) y lo apartado antes se libera al apartar
# ¿Qué servicio? El que nombra por número; si no, el último con opciones, apartado o con fecha y hora.
# nil = no nombra unidades, no pregunta por su disponibilidad o no hay a qué servicio aplicarlo.
# Solo corre con casos de @solicitudes abiertos (Actions): los demás agentes no pasan por aquí.
# ================================================================================

class ContactTrackings::ServiceRequests::NamedUnit
  CODE_RE = /\b([a-z]{1,4})\s?-?\s?(\d{1,4})\b/i
  # La pregunta es por tenerla: «¿está libre la TP-64?» en cualquier ruta; «¿no la tienes?», «mejor la
  # TP-64» solo en la ruta de @solicitudes («qué placas tiene la TP-63» es de la ruta de datos).
  FREE_RE = /disponib|libre|desocupad|ocupad/i
  ASK_RE = /\btienes\b|\btienen\b|\bhay\b|mejor|prefiero|quiero|ap[aá]rt|agend|cambi|en\s+vez/i

  # «TP-05» → «TP5»: mismas letras y mismo número, sin ceros a la izquierda ni guion.
  def self.normalize(letras, numero)
    "#{letras.upcase}#{numero.to_i}"
  end

  # cases: los abiertos de la conversación, en orden. referenced: el número que nombró («el 2»).
  def initialize(tracking:, message:, timezone:, cases:, branch: nil)
    @tracking = tracking
    @message = message
    @timezone = timezone
    @casos = cases
    @branch = branch
    @texto = message.content.to_s
  end

  def call(referenced: nil)
    pedidos = asks? ? named_codes : []
    return nil if pedidos.empty?

    conocidos = pedidos.select { |codigo| units.key?(codigo) }
    return unknown_text(pedidos) if conocidos.empty?

    caso = target(referenced)
    caso ? offer(caso, units[conocidos.first]) : nil
  end

  private

  def asks?
    pregunta = @texto.match?(FREE_RE) || (@texto.match?(ASK_RE) && ContactTrackings::ServiceRequests::Turn.route?(@branch&.escalation))
    pregunta && route.present? && units.any?
  end

  # Los códigos que el cliente escribió con las letras que usa la hoja (TP): «para 2 tons» no es una unidad.
  def named_codes
    @texto.scan(CODE_RE).filter_map do |letras, numero|
      self.class.normalize(letras, numero) if prefixes.include?(letras.upcase)
    end.uniq
  end

  # { «TP64» => fila }: cada celda de la hoja que es un código de unidad.
  def units
    return {} if route.nil?

    @units ||= scheduler.unit_rows.each_with_object({}) do |fila, acc|
      fila.each_value do |valor|
        texto = valor.to_s.strip
        next unless (partes = texto.match(/\A([a-z]{1,4})\s?-?\s?(\d{1,4})\z/i))

        acc[self.class.normalize(partes[1], partes[2])] ||= fila
      end
    end
  end

  def prefixes
    @prefixes ||= units.keys.map { |codigo| codigo[/\A[A-Z]+/] }.uniq
  end

  def unknown_text(pedidos)
    escritos = @texto.scan(CODE_RE).select { |letras, numero| pedidos.include?(self.class.normalize(letras, numero)) }
                     .map { |letras, numero| "#{letras.upcase}-#{numero}" }.uniq
    nombre = escritos.to_sentence(two_words_connector: ' ni ', last_word_connector: ' ni ')
    "#{escritos.one? ? "La #{nombre} no la tengo" : "#{nombre} no las tengo"} en mi lista de unidades. " \
      'Si quieres, te busco otra que aguante tu carga.'
  end

  def target(referenced)
    nombrado = referenced.to_i.positive? ? @casos[referenced - 1] : nil
    return nombrado if nombrado

    con_hora = @casos.select { |caso| scheduled_request?(caso) }.reverse
    %w[oferta meeting_id].each do |clave|
      caso = con_hora.find { |c| c.metadata[clave].present? }
      return caso if caso
    end
    con_hora.first
  end

  def scheduled_request?(caso)
    datos = caso.metadata['servicio'].to_h
    datos['date'].present? && datos['time'].present?
  end

  def offer(caso, fila)
    numero = @casos.index(caso).to_i + 1
    plan = scheduler.plan_unit(caso, numero, fila)
    ContactTrackings::ServiceRequests::Turn.new(tracking: @tracking, message: @message, branch: route, timezone: @timezone)
                                           .show([ContactTrackings::ServiceRequests::Registry::Entry.new(ticket: caso, created: false)],
                                                 { caso.id => plan })
  end

  def scheduler
    @scheduler ||= ContactTrackings::ServiceRequests::Scheduler.new(tracking: @tracking, route: route, timezone: @timezone)
  end

  def route
    @route ||= ContactTrackings::RouteMap.parse(@tracking&.complementary_prompt.to_s).routes
                                         .find { |r| ContactTrackings::ServiceRequests::Turn.route?(r.escalation) }
  end
end
