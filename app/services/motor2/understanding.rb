# frozen_string_literal: true

# Motor 2.0 — «Entender el mensaje» (2026-12-09, plática guiada): antes de contestar, una consulta corta dice qué
# quiere el cliente en su último mensaje y de qué cosa habla. Con eso Motor2::Skills::Conversation decide la etapa, lo
# que toca ahora y lo que el código hace solo (ver todo, la foto de esa unidad, aceptar que no tiene un dato).
# Si falla (sin IA, error), nil: el agente sigue como antes.
#
#   Motor2::Understanding.new(account, history, offered: ['Nissan Sentra', 'Honda Civic']).call
#   → { 'quiere' => 'foto', 'busca' => '', 'sobre' => 2, 'no_tiene' => [] }
class Motor2::Understanding < Cases::Ai::BaseService
  WANTS = %w[saludo busca_algo ver_todo otra_opcion detalle foto precio dar_dato no_tiene_dato objecion cita persona
             despedida otro].freeze
  FIELDS = %w[correo empresa nombre ciudad].freeze
  LAST = 6
  SYSTEM = <<~TEXT.freeze
    Lees una plática entre un cliente y el agente de una empresa (ventas o atención) y dices qué quiere el cliente en su
    ÚLTIMO mensaje. Contesta SOLO JSON:
    { "quiere": "#{WANTS.join('|')}",
      "busca": "lo que dice que busca o necesita, en pocas palabras (p. ej. «sedán familiar», «corte de cabello»); '' si no lo dijo en la plática",
      "sobre": número de la lista OFRECIDO de la cosa de la que habla (o 0 si no habla de una de esas),
      "no_tiene": ["correo|empresa|nombre|ciudad" que dice que NO tiene o no quiere dar] }
    Qué significa «quiere»:
    - saludo: solo saluda. busca_algo: dice qué busca o necesita. ver_todo: pregunta qué tienen o qué le ofrecen sin decir
      qué busca («¿qué me ofreces?», «¿qué tienen?»). otra_opcion: pide algo distinto a lo que ya le ofrecieron («¿no
      tienes otro?»). detalle: pregunta un dato de algo (km, medidas, cómo funciona). foto: pide foto, imagen o video.
      precio: pregunta el precio. dar_dato: da su nombre, correo, empresa o contesta una pregunta. no_tiene_dato: dice que
      no tiene o no quiere dar un dato. objecion: «está caro», «lo pienso». cita: quiere agendar, visitar o ver horarios.
      persona: pide hablar con alguien. despedida: se despide o agradece al final. otro: nada de lo anterior.
    - «sobre»: si pide foto o detalle sin decir de cuál, es la última de la que se habló.
  TEXT

  def initialize(account, history, offered: [])
    super(account: account)
    @history = Array(history).last(LAST)
    @offered = Array(offered)
  end

  def call
    return nil if @history.empty? || @history.last[:role].to_s != 'user'

    data = chat(system: SYSTEM, user: user_text, json: true, temperature: 0, max_tokens: 150)
    data.is_a?(Hash) ? clean(data) : nil
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_2', level: 'warning')
    Rails.logger.warn("[Motor2::Understanding] #{e.class}: #{e.message}")
    nil
  end

  private

  def user_text
    talk = @history.map { |m| "#{m[:role].to_s == 'user' ? 'CLIENTE' : 'AGENTE'}: #{m[:content].to_s.squish.first(400)}" }
    offered = @offered.each_with_index.map { |title, i| "#{i + 1}. #{title}" }
    "OFRECIDO:\n#{offered.presence&.join("\n") || '(nada)'}\n\nPLÁTICA:\n#{talk.join("\n")}"
  end

  def clean(data)
    sobre = data['sobre'].to_i
    { 'quiere' => data['quiere'].to_s.presence_in(WANTS) || 'otro', 'busca' => data['busca'].to_s.squish.first(120),
      'sobre' => (sobre if sobre.between?(1, @offered.size)), 'no_tiene' => Array(data['no_tiene']).map(&:to_s) & FIELDS }
  end

  def model = AiModels::REVIEW
end
