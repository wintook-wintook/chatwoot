# Dali investiga en la plática · I4 (docs/dali_investiga_en_la_platica_plan.md): la herramienta investigar_a_fondo del chat de Dali. Se incluye en
# PortalCommunity::DaliAnswer. Si toca o no lo decide PortalCommunity::DeepReview; la corre ChatReply, ya guardado el mensaje.
# I6: el modelo casi nunca la pedía. Si la revisión de este turno no explica lo que cuenta la persona (PortalCommunity::CauseCheck), empieza sola.
module PortalCommunity::DaliDeepReview
  include PortalCommunity::DaliStillThere

  ASKED_MAX = 6 # mensajes de la persona que ve CauseCheck
  # «Te avisaré», «voy a escalarlo», «ya inicié una investigación»: solo es cierto si de verdad empezó.
  PROMISE = /
    \bte\s+(?:avisar[eé]|aviso\s+(?:en\s+cuanto|cuando)|informar[eé]|mantendr[eé])\b | \bte\s+lo\s+har[eé]\s+saber\b |
    \b(?:voy|vamos)\s+a\s+(?:escalar|investigar)\p{L}*\b | \ben\s+cuanto\s+tenga(?:mos)?\s+m[aá]s\s+informaci[oó]n\b |
    \b(?:he\s+(?:iniciado|comenzado|empezado)|inici[eé]|comenc[eé]|empec[eé])\s+(?:a\s+investigar|una\s+(?:revisi[oó]n|investigaci[oó]n))
  /xi
  PROMISE_SENTENCE = /[^.!?\n]*(?:#{PROMISE})[^.!?\n]*[.!?]*[ \t]*/

  private

  # I4: empieza en segundo plano; el aviso lo pone el sistema al final de la respuesta (with_deep_notice).
  def investigate(call, _args, tools, _choices)
    return no_company(call) unless tools

    found = deep_review? ? begin_review(tools.support_session_used || @chat.support_session, tools) : { error: 'función desconocida' }
    @investigation = found if found.is_a?(SupportInvestigation)
    started = { ok: true, nota: 'Ya empezó. Dile en una o dos frases qué revisaste. No des una causa ni descartes ninguna, no ofrezcas pasarlo a ' \
                                'una persona y no digas cuánto tarda: eso lo agrega el sistema.' }
    { role: 'tool', tool_call_id: call['id'], content: (@investigation ? started : found).to_json }
  end

  def begin_review(session, tools)
    known_already?(session, tools) ? { error: ALREADY } : PortalCommunity::DeepReview.new(session).start
  end

  # Si empezó una investigación, manda su aviso; si preguntó algo (@ask), la pregunta.
  def conclude(content, tools, choices)
    return started(content, tools, choices) if @investigation
    return @ask if @ask
    return finish(still_there_text(@still_there, tools), tools, choices) if @still_there

    session = session_to_judge(content, tools) if tools && deep_review?
    return keep_word(finish(content, tools, choices)) unless session

    investigate_alone(session, content, tools, choices)
  end

  # Con hallazgos a la mano, lo que escribe el modelo al empezar los niega («confirmo que no es la restricción»): no se manda.
  def started(content, tools, choices)
    content = deep_text(:checked) if @investigation.support_session.causes.any?
    with_deep_notice(finish(content, tools, choices))
  end

  # La que se revisó en este mensaje o, si promete algo o la persona dijo «Sigue igual», la que siga abierta.
  # Si solo falta que diga cuál conversación, primero que la diga.
  def session_to_judge(content, tools)
    session = tools.support_session_used || (@chat.support_session if outcome.still? || PROMISE.match?(content.to_s))
    session if PortalCommunity::DeepReview.new(session&.reload).possible? && !just_asked_which?(session)
  end

  def just_asked_which?(session)
    session.findings.last.to_h['code'].to_s.end_with?('.need_conversation') && @chat.support_session_id != session.id
  end

  # D3: solo si lo revisado no explica lo que cuenta. Lo que escribió el modelo no se manda: pudo dar por causa algo que no lo es.
  def investigate_alone(session, content, tools, choices)
    verdict = judge(session)
    return keep_word(finish(content, tools, choices)) unless verdict == :unexplained

    cause = still_there(session, tools)
    return finish(still_there_text(cause, tools), tools, choices) if cause

    found = PortalCommunity::DeepReview.new(session).start(unrelated: true)
    @investigation = found if found.is_a?(SupportInvestigation)
    return with_deep_notice(finish(deep_text(:checked), tools, choices)) if @investigation
    return keep_word(finish(content, tools, choices)) if session.causes.empty?

    not_explained(session)
  end

  # Si CauseCheck no contesta: que no haya causa y que suene a falla.
  def judge(session)
    told = outcome.still? ? outcome.still.causes.pluck('code') : []
    verdict = cause_check(session, told).verdict
    return verdict if verdict

    :unexplained if !Support::AutoInvestigation.known_cause?(session) && Support::ProblemText.match?("#{session.problem} #{@question_text}")
  end

  # ChatReply ya guardó el de ahora; se agrega por si contestan sin ella.
  def asked_so_far
    texts = @chat.company_messages.where(role: 'user').reorder(:id).last(ASKED_MAX).map(&:content)
    texts.last == @question_text ? texts : texts + [@question_text]
  end

  # No se pudo investigar (topes) y lo que se encontró es de otra cosa: se dice, sin darlo como causa.
  def not_explained(session)
    @chat.update!(support_session_id: session.id)
    offer = handoff.available? ? handoff.offer : {}
    PortalCommunity::DaliAnswer::Result.new(content: [deep_text(:not_explained), offer[:ask]].compact.join("\n\n"),
                                            choices: offer[:choices].to_a, article_ids: [], answered: true, support: true)
  end

  # No empezó nada: se quita la frase que lo promete. Con un caso levantado sí hay quien le avise.
  def keep_word(result)
    return result if result.failed || @investigation || @chat.support_session&.case_ticket_id || !result.content.match?(PROMISE)

    result.content = result.content.gsub(PROMISE_SENTENCE, '').strip.presence || deep_text(:not_explained)
    result
  end

  def deep_text(key, **) = I18n.t("portal_community.chat.deep_review.#{key}", **)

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
