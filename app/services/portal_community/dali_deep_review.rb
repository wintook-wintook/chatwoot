# Dali investiga en la plática · I4 (docs/dali_investiga_en_la_platica_plan.md): la herramienta investigar_a_fondo del chat de Dali. Se incluye en
# PortalCommunity::DaliAnswer. Si toca o no lo decide PortalCommunity::DeepReview; la corre ChatReply, ya guardado el mensaje.
module PortalCommunity::DaliDeepReview
  private

  # I4: empieza en segundo plano; el aviso lo pone el sistema al final de la respuesta (with_deep_notice).
  def investigate(call, _args, tools, _choices)
    return no_company(call) unless tools

    session = tools.support_session_used || @chat.support_session
    found = deep_review? ? PortalCommunity::DeepReview.new(session).start : { error: 'función desconocida' }
    @investigation = found if found.is_a?(SupportInvestigation)
    started = { ok: true, nota: 'Ya empezó. Dile en una o dos frases qué revisaste y qué NO es la causa. No des una causa, no ofrezcas pasarlo a ' \
                                'una persona y no digas cuánto tarda: eso lo agrega el sistema.' }
    { role: 'tool', tool_call_id: call['id'], content: (@investigation ? started : found).to_json }
  end

  # Si empezó una investigación, manda su aviso; si preguntó algo (@ask), la pregunta.
  def conclude(content, tools, choices)
    return with_deep_notice(finish(content, tools, choices)) if @investigation

    @ask || finish(content, tools, choices)
  end

  def deep_review? = @portal.deep_review_enabled?

  def deep_notice = I18n.t('portal_community.chat.deep_review.started')

  # Aunque el modelo se quede sin contestar, la investigación ya va: hay que decirlo.
  def with_deep_notice(result)
    notice = deep_notice
    result.content = result.failed ? notice : "#{result.content}\n\n#{notice}"
    result.failed = nil
    result.answered = result.support = true
    result.choices = result.proposals = []
    result.investigation = @investigation
    result
  end

  # I4: solo si está prendido.
  def deep_rule
    return '' unless @member && deep_review?

    '- Algo de su cuenta FALLA, ya lo revisaste y la revisión NO trajo la causa (o lo que trajo no explica lo que le pasa): llama ' \
      "investigar_a_fondo, en vez de ofrecer una persona o dar una causa que no comprobaste. Si dice error, ofrece pasarlo a una persona.\n"
  end
end
