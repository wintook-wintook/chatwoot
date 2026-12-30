# Lo que hacen las herramientas propias del chat de Dali (PortalCommunity::DaliTools). Se incluye en DaliAnswer, que
# trae @member (la empresa, si ya se sabe), @guides, @zone y @user. Las que preguntan algo dejan la respuesta en @ask y el
# modelo ya no escribe nada en ese turno. Las que consultan su cuenta: PortalCommunity::DaliAccountTools.
module PortalCommunity::DaliToolRunner
  MAX_OPTIONS = 4 # botones de una aclaración
  ASKED_AGAIN = 3 # respuestas atrás en que se busca la misma pregunta
  REVIEWS = { 'diagnosticar_canal' => :diagnose_channel, 'revisar_conversacion' => :review_conversation,
              'investigar_a_fondo' => :investigate }.freeze

  private

  # F3/F5: tras «Sigue igual», lo que ya le explicó no le vuelve a llegar con sus pasos.
  def tools_for(member, text)
    super.tap { |tools| tools.support_told = outcome.still&.causes.to_a.pluck('code') }
  end

  def own_tool(name, args) # rubocop:disable Metrics/CyclomaticComplexity -- una línea por herramienta
    case name
    when 'buscar_guias' then @guides.search(args['texto'])
    when 'mi_cuenta' then account_facts(args)
    when 'resultados_campanas' then campaign_results(args)
    when 'necesito_empresa' then ask_for_company
    when 'no_lo_se' then (@unknown = true) && { ok: true }
    when 'pedir_aclaracion' then ask_with(args['pregunta'], Array(args['opciones']).first(MAX_OPTIONS))
    when 'hablar_con_persona' then offer_person(args['motivo'])
    when 'probar_canal' then test_channel(args['canal'])
    when 'cambiar_empresa' then change_company(args['empresa'])
    else { error: 'función desconocida' }
    end
  end

  # support true: su 👎 no busca otra respuesta en las guías.
  def ask_with(question, options)
    return { error: 'Falta la pregunta.' } if question.blank?

    options = options.map { |option| option.to_s.squish }.compact_blank.uniq
    @ask = PortalCommunity::DaliAnswer::Result.new(content: question.to_s, choices: options, article_ids: [], answered: true, support: true)
    { ok: true }
  end

  # reason: lo que Dali no puede revisar, antes de la pregunta (así el «sí» ya vale y no se pregunta dos veces).
  def offer_person(reason = nil)
    return { error: 'Ahora no se puede pasar a una persona; díselo y sugiérele escribir a su Administrador.' } unless handoff.available?

    reason = reason.to_s.squish.truncate(300).upcase_first.sub(/[^.!?…]\z/, '\0.').presence
    ask_with([reason, handoff.offer[:ask]].compact.join("\n\n"), handoff.offer[:choices])
  end

  def company_offer
    @company_offer ||= PortalCommunity::CompanyOffer.new(portal: @portal, chat: @chat, user: @user, members: memberships)
  end

  def offer_switch(member)
    ask_with(*company_offer.offer(member).values_at(:ask, :choices))
    @ask
  end

  # F2: solo ofrece el cambio; lo hace el código cuando acepta (PortalCommunity::CompanyOffer).
  def change_company(name)
    found = company_offer.find(name)
    return { error: 'Ya están hablando de esa empresa: contesta su pregunta.' } if @member && found == [@member]
    return offer_switch(found.first) && { ok: true } if found.one?

    which_company(found)
  end

  def which_company(found)
    error = found.any? ? 'Hay varias con ese nombre: pregúntale cuál con pedir_aclaracion.' : 'No está en ninguna empresa con ese nombre: díselo.'
    { error: error, empresas: (found.presence || company_offer.others).map { |member| company_offer.label(member) } }
  end

  # La tarjeta del test del canal; empieza cuando la persona lo pide (ChatChannelTestsController).
  def test_channel(name)
    return ask_for_company unless @member

    offered = PortalCommunity::ChannelTestCard.offer(name, **account_scope)
    return offered if offered[:error]

    ask_with(offered[:ask], offered[:choices]).tap { @ask.channel_test = offered[:test] }
  end

  def account_scope = { account: @member.account, user: @user, grant: Access::Grant.for(@member), zone: @zone }

  # F7: primero cuál y qué le pasa; con eso, la revisión de soporte de esa bandeja.
  def diagnose_channel(call, args, tools, choices)
    return no_company(call) unless tools

    step = PortalCommunity::ChannelDiagnosis.new(**account_scope).step(canal: args['canal'], sintoma: args['sintoma'])
    if step[:inbox]
      offer_test(step[:inbox], choices)
      return check_now(call, tools, choices, "#{step[:inbox].name}: ", problem: step[:sintoma],
                                                                       checks: step[:checks], inbox: step[:inbox].id.to_s)
    end

    asked = asked_before(step[:ask])
    return check_every_channel(call, args, tools, choices, asked) if asked

    result = step[:error] ? step : ask_with(*step.values_at(:ask, :choices))
    { role: 'tool', tool_call_id: call['id'], content: result.to_json }
  end

  # La misma pregunta, si ya se le hizo hace poco: no supo contestarla. Con «no sé en cuál» se la hacía hasta 6 veces (I6).
  def asked_before(question)
    return if question.blank?

    @chat.company_messages.where(role: 'assistant').reorder(id: :desc).limit(ASKED_AGAIN).find { |message| message.content == question }
  end

  # No sabe cuál: se revisan todas, por lo que contó antes de que se le preguntara.
  def check_every_channel(call, args, tools, choices, asked)
    told = @chat.company_messages.where(role: 'user', id: ...asked.id).reorder(:id).last&.content.presence || @question_text
    symptoms = PortalCommunity::ChannelDiagnosis::SYMPTOMS
    check_now(call, tools, choices, told.squish.truncate(300), checks: symptoms.fetch(args['sintoma'].to_s, symptoms['todo']).last)
  end

  # Después de revisarlo, el botón para probarlo de ida y vuelta.
  def offer_test(inbox, choices)
    return unless @member.administrator? && Support::ChannelTester.kind(inbox)

    choices.unshift(I18n.t('portal_community.chat.channel_test.choice_try', inbox: inbox.name))
  end

  def outcome = @outcome ||= PortalCommunity::SupportOutcome.new(chat: @chat, user: @user, handoff: handoff)

  # Se revisó y nada salió mal, o ya dijo que sigue igual: la salida es una persona.
  def person_choice(session)
    return [] if session.nil? || !session.open? || !handoff.available?
    return [] if session.problem_codes.any? && !outcome.still?

    [I18n.t('portal_community.ui.chat_handoff')]
  end

  # Con el número (o la liga) y el error que señala, todo lo que tocó esa conversación.
  def review_conversation(call, args, tools, choices)
    return no_company(call) unless tools

    check = { checks: ['conversation'], conversation: args['numero'], message: args['mensaje'] || @link&.dig(:message) }
    check_now(call, tools, choices, "Conversación ##{args['numero']}: ", problem: args['error'].presence || 'revisarla', **check)
  end

  # support_check de un asunto (una bandeja, una conversación). La revisión abierta solo se sigue si es del mismo; si no,
  # va una nueva (session_id 0): se mezclaban los hallazgos y el caso salía con el problema anterior.
  def check_now(call, tools, choices, subject, **args)
    open_session = @chat.support_session
    same = open_session&.open? && open_session.problem.start_with?(subject.strip)
    args = args.compact.merge(problem: "#{subject}#{args[:problem]}", session_id: same ? open_session.id : 0)
    use_tool(call.merge('function' => { 'name' => 'support_check', 'arguments' => args.to_json }), tools, choices)
  end
end
