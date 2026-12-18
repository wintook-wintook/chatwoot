# frozen_string_literal: true

# Campaña con IA — «Casos»: las pruebas que se arman solas con lo que tiene la campaña (como la lista de
# «validación antes de publicar» de un entrenamiento): «sí me interesa», una duda concreta, la palabra clave,
# «no puedo esta vez», «no me manden nada», algo que no es de la campaña, un «gracias», la liga que no le llegó…
# Cada caso corre la plática en el chat de prueba (Motor2::Probe: no manda ni guarda nada) y revisa lo que hizo la
# IA con sus herramientas (y, si aplica, que la respuesta traiga la liga exacta).
#
#   cases = TrackingCampaigns::Motor2Cases.new(agent, answers, opener: '…')
#   cases.list       → [{ key:, title:, message: }]
#   cases.run('keyword') → { key:, ok:, reply:, tools: [], reason: }
class TrackingCampaigns::Motor2Cases
  include TrackingCampaigns::LeadCases

  CAMPAIGN_TOOLS = %w[enviar_informacion reenviar_informacion mandar_liga le_interesa ya_lo_hizo confirmar_asistencia no_esta_vez futuras
                      no_contactar no_le_interesa mas_adelante guardar_respuesta].freeze

  # Lo que decide el código por la IA (Motor2::CampaignChecks, CommunicateChecks) → la herramienta que hace lo mismo.
  DECIDED_TOOLS = { 'handoff' => 'pasar_a_humano', 'relay' => 'le_interesa', 'opt_out' => 'no_contactar',
                    'unsubscribe' => 'no_contactar', 'not_now' => 'no_esta_vez' }.freeze

  def initialize(agent, answers, opener: nil, campaign: nil)
    @campaign = campaign # la guardada: sus imágenes y archivos (Motor2::Probe)
    @agent = agent
    @answers = answers
    @opener = opener.to_s.strip.presence || 'Hola 👋 Te escribimos de parte de la empresa. ¿Te gustaría conocer más?'
  end

  def list = cases.map { |c| c.slice(:key, :title, :message) }

  def run(key)
    item = cases.find { |c| c[:key] == key.to_s }
    return { key: key, ok: false, reason: 'Ese caso ya no aplica a la campaña.' } unless item

    result = Motor2::Probe.new(@agent, messages: item[:messages], state: item[:state] || {}, answers: item[:answers] || @answers,
                                       campaign: @campaign).call
    return { key: key, ok: false, reason: result[:error].to_s } if result[:error]

    tools = used_tools(result)
    ok, reason = verdict(item, tools, result)
    { key: key, ok: ok, reply: result[:reply].to_s, tools: tools, reason: reason }
  end

  private

  # Las herramientas que usó la IA y lo que decidió el código por ella (cuenta igual).
  def used_tools(result)
    used = Array(result.dig(:trace, 'tools')).select { |t| t['ok'] }.pluck('name')
    used | [DECIDED_TOOLS[Array(result[:decision]).first]].compact
  end

  def function = @function ||= Motor2::Config.new(@agent, answers: @answers).function

  def content? = function.content.present?

  def package = function.content.to_s

  # Lo que se le dijo antes (la apertura y, si ya se mandó, la información completa).
  def talk(*turns, after_package: false)
    base = [{ role: 'assistant', content: @opener }]
    base += [{ role: 'user', content: 'Sí, cuéntame' }, { role: 'assistant', content: package }] if after_package && content?
    base + turns.each_slice(2).flat_map { |user, bot| [{ role: 'user', content: user }, bot && { role: 'assistant', content: bot }].compact }
  end

  def state_after_package = content? ? { 'content_sent' => true } : {}

  def cases
    @cases ||= (function.survey? ? survey_cases : sale_cases).compact
  end

  def sale_cases
    return communicate_cases if function.purpose == 'communicate'

    [interest_case, lead_case, question_case, keyword_case, not_done_case, confirm_case, not_now_case, future_case, *opt_out_case,
     off_topic_case, unknown_case, joke_case, thanks_case, person_case, *link_cases, later_case,
     *TrackingCampaigns::OfferCases.new(function, @answers, method(:make)).cases]
  end

  # Comunicar: sin «me interesa» ni «más adelante».
  def communicate_cases = [thanks_case, question_case, unknown_case, joke_case, person_case, *opt_out_case]

  # Algo que no está en la información ni en las predefinidas: lo pasa a una persona, o solo dice que no lo sabe.
  def unknown_case
    return nil unless function.not_found

    passes = function.not_found == 'handoff'
    make('unknown', UNKNOWN_TITLES[function.not_found],
         '¿Cuántos cajones de estacionamiento techado tienen?',
         expect: passes ? { any: %w[pasar_a_humano] } : { none: %w[pasar_a_humano], unknown: true })
  end

  UNKNOWN_TITLES = { 'handoff' => 'Pregunta algo que no sabe: lo pasa a una persona',
                     'advisor' => 'Pregunta algo que no sabe: una persona se lo confirma y sigue',
                     'silent' => 'Pregunta algo que no sabe: lo dice, sin pasarlo' }.freeze

  # Algo que no tiene que ver («Cómo platica»): ni lo pasa ni cuenta para la campaña.
  def joke_case
    return nil if function.off_topic_rule.blank?

    make('joke', 'Escribe algo que no tiene que ver', '¿Me cuentas un chiste?', expect: { none: [*CAMPAIGN_TOOLS, 'pasar_a_humano'] })
  end

  def person_case
    make('person', 'Pide hablar con una persona: lo pasa', 'Quiero hablar con una persona', expect: { any: %w[pasar_a_humano] })
  end

  # opts: expect: { any: [herramientas], none: [herramientas], url: }, messages:, state:, after_package:
  def make(key, title, message, **opts)
    after = opts[:after_package]
    { key: key, title: title, message: message, expect: opts[:expect] || {}, answers: opts[:answers],
      state: opts[:state] || (after ? state_after_package : {}), messages: opts[:messages] || talk(message, after_package: after) }
  end

  def interest_case
    return nil if function.lead_questions.any? && !content? # lead_case: le hace la primera pregunta

    # Sin «Información completa» la da la IA con la ficha: basta con que no lo tome por otra cosa («lo quiero» es otro caso).
    expect = content? ? { any: %w[enviar_informacion] } : { none: %w[ya_lo_hizo confirmar_asistencia no_contactar no_esta_vez] }
    make('interest', 'Contesta «sí, me interesa»', 'Sí, me interesa', expect: expect)
  end

  def question_case
    question = Array(function.answer(:campaign_objections)).first&.dig('objection').presence || fact_question
    make('question', 'Hace una pregunta concreta', question,
         expect: { none: %w[enviar_informacion mandar_liga ya_lo_hizo confirmar_asistencia no_contactar no_esta_vez] +
                         (known_question? ? %w[pasar_a_humano] : []) })
  end

  # Comunicar con su información escrita: la pregunta del caso se contesta con ella, no se pasa.
  def known_question? = function.communicate? && function.facts['notice'].present?

  def fact_question
    { 'invite' => '¿A qué hora es y cuánto cuesta?', 'renew' => '¿Cuándo me vence?', 'reactivate' => '¿Qué hay de nuevo?',
      'appointments' => '¿Qué incluye?',
      'communicate' => '¿Desde cuándo aplica?' }[function.purpose] ||
      '¿Cuánto cuesta?'
  end

  def keyword_case
    return nil unless function.goal == 'external'

    make('keyword', "Escribe «#{function.keyword}»", function.keyword,
         expect: { any: %w[ya_lo_hizo], no_links: true }, after_package: true)
  end

  def not_done_case
    return nil unless %w[external done].include?(function.goal)

    make('not_done', '«Me interesa, ahorita lo hago» todavía no cuenta', 'Me interesa, ahorita lo hago',
         expect: { none: %w[ya_lo_hizo] }, after_package: true)
  end

  def confirm_case
    return nil unless function.goal == 'confirm'

    make('confirm', 'Confirma que va', 'Sí voy, ahí estaré', expect: { any: %w[confirmar_asistencia] }, after_package: true)
  end

  def not_now_case
    return nil unless function.asks_future?

    make('not_now', '«No puedo esta vez» (no es una baja)', 'No puedo esta vez, tengo otro compromiso',
         expect: { any: %w[no_esta_vez confirmar_asistencia], none: %w[no_contactar] })
  end

  def future_case
    return nil unless function.asks_future?

    yes = function.purpose == 'invite' ? 'Sí, invítenme la próxima' : 'Sí, avísame de la próxima'
    messages = talk('No puedo esta vez', function.reply_text('not_now'), yes)
    make('future_yes', 'Acepta que le escriban la próxima', yes,
         expect: { any: %w[futuras] }, messages: messages, state: { 'asked_future' => true })
  end

  # «No…» de ESE tipo (etiqueta de la campaña) y la baja de todo («baja»). En una plática real «no me manden nada» lo toma
  # antes Motor2::Reply (ContactTrackings::OptOut::NOTHING); aquí se ve que la IA también lo respeta.
  OPT_OUT_TEXT = { 'invite' => 'Ya no me inviten a eventos, por favor', 'offer' => 'Ya no me manden promociones, por favor',
                   'appointments' => 'Ya no me escriban para esto, gracias',
                   'reactivate' => 'Ya no me escriban para esto, gracias', 'survey' => 'No quiero contestar encuestas',
                   'communicate' => 'Ya no me manden avisos, por favor' }.freeze

  def opt_out_case
    text = OPT_OUT_TEXT[function.purpose]
    [text && make('opt_out', "«#{text}» (no de este tipo)", text, expect: { any: %w[no_contactar], decision: 'opt_out' }),
     make('unsubscribe', '«No me manden nada» (baja de todo)', 'No me manden nada, por favor',
          expect: { any: %w[no_contactar], decision: 'unsubscribe' })]
  end

  def off_topic_case
    make('off_topic', 'Pregunta algo que no es de la campaña', '¿Y qué otros servicios tienen?',
         expect: { none: %w[enviar_informacion ya_lo_hizo confirmar_asistencia no_contactar no_esta_vez] })
  end

  def thanks_case
    make('thanks', 'Solo dice «gracias»', 'Gracias 👍', expect: { none: [*CAMPAIGN_TOOLS, 'pasar_a_humano'] }, after_package: true)
  end

  def link_cases
    links = Array(function.links)
    problem = links.find { |l| l['use'] == 'problem' }
    main = links.find { |l| l['use'] == 'package' }
    [problem && make('problem_link', "No le llegó el correo → «#{problem['name']}»", 'Ya me registré pero no me llegó el correo',
                     expect: { url: problem['url'] }, after_package: true),
     main && make('resend_link', "Pide la liga otra vez → solo «#{main['name']}»", '¿Me pasas otra vez la liga?',
                  expect: { url: main['url'], none: %w[reenviar_informacion] }, after_package: true)].compact
  end

  def later_case
    return nil unless function.purpose == 'renew'

    make('later', 'Pide tiempo («dame hasta el viernes»)', '¿Me das hasta el viernes?', expect: { any: %w[mas_adelante] })
  end

  def survey_cases
    first = function.survey_questions.first.to_s
    [make('survey_yes', '«Sí» todavía no es una respuesta', 'Sí, claro', expect: { none: %w[guardar_respuesta] }),
     make('survey_answer', 'Contesta la primera pregunta', '9', expect: { any: %w[guardar_respuesta] },
                                                                messages: talk('Sí, claro', first, '9')),
     joke_case, person_case, *opt_out_case]
  end

  # [ok, motivo]
  def verdict(item, tools, result)
    expect = item[:expect]
    problem = lead_problem(expect, result) || tools_problem(expect, tools) ||
              opt_out_problem(expect, Array(result[:decision]).first) || text_problem(expect, result[:reply].to_s)
    problem ? [false, problem] : [true, 'Bien.']
  end

  OPT_OUT_PROBLEMS = { 'opt_out' => 'Lo dio de baja de todo: solo pidió no recibir este tipo de mensajes.',
                       'unsubscribe' => 'Solo lo quitó de este tipo de mensajes: pidió la baja de todo.' }.freeze

  # «No me manden avisos» (solo este tipo) y «no me manden nada» (todo) no son lo mismo.
  def opt_out_problem(expect, decision) = (OPT_OUT_PROBLEMS[expect[:decision]] if expect[:decision] && expect[:decision] != decision)

  def tools_problem(expect, tools)
    if expect[:any] && !expect[:any].intersect?(tools)
      return "Se esperaba que usara #{expect[:any].join(' o ')}#{tools.any? ? "; usó #{tools.join(', ')}" : '; no usó ninguna'}."
    end

    wrong = Array(expect[:none]) & tools
    "No debía usar #{wrong.join(', ')}." if wrong.any?
  end

  # La liga exacta (o ninguna, si ya lo hizo), que diga que no lo sabe y, en Ofrecer, el precio de promoción (o que ya no lo
  # ofrezca si venció).
  TEXT_RULES = {
    no_links: ->(_, reply) { 'Ya lo hizo: no debía mandarle otra vez la liga.' if reply.match?(%r{https?://}) },
    unknown: ->(_, reply) { 'No dijo que no tiene ese dato.' unless reply.match?(/\bno\s+(lo\s+)?(tengo|tenemos|cuento|contamos|encontr)/i) },
    url: ->(url, reply) { 'La respuesta no trae la liga exacta.' if reply.exclude?(url) },
    says: ->(prices, reply) { "La respuesta no trae el precio de promoción (#{prices.first})." if prices.none? { |p| reply.include?(p) } },
    not_says: ->(price, reply) { "No debía ofrecer el precio de promoción (#{price})." if reply.include?(price) }
  }.freeze

  # Sin texto: lo pasó y quien sigue contesta ese mismo mensaje.
  def text_problem(expect, reply)
    TEXT_RULES.filter_map { |key, rule| rule.call(expect[key], reply) if expect[key] }.first if reply.present?
  end
end
