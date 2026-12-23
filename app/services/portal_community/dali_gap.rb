# Centro de ayuda · Comunidad (F6): en el portal de Dali, lo que el chat no supo contestar y las respuestas con 👎
# se suman a «Preguntas sin respuesta» de Super Admin (AssistantGuideGap), igual que lo que Dali no supo en el panel.
#   no_guide    → el chat no encontró ningún artículo
#   not_covered → encontró artículos pero no traían la respuesta, o el visitante calificó 👎
module PortalCommunity::DaliGap
  PAGE = 'Centro de ayuda · chat'.freeze

  module_function

  def unanswered(portal, message)
    return unless portal.dali_portal?

    record(portal, message, message.article_ids.blank? ? 'no_guide' : 'not_covered', message.content)
  end

  # Un 👎 cuenta una sola vez por respuesta (message.gap_counted lo recuerda):
  #   👎 definitivo        suma la pregunta (occurrences + 1)
  #   👎 con intento nuevo  no suma todavía: el chat vuelve a buscar (final: false)
  #   👎 + motivo          solo actualiza la respuesta guardada, no suma
  #   👎 → 👍              la persona se corrigió: quita lo que ese 👎 había sumado
  # Solo si la respuesta parecía buena: si ya era «no supe», se registró al contestarla.
  def rating_changed(portal, message, final: true)
    return unless portal.dali_portal? && message.answered

    if message.rating == 'down'
      count_down(portal, message) if final || message.gap_counted
    elsif message.gap_counted
      AssistantGuideGap.uncount!(account: portal.account, question: message.question, reason: 'not_covered')
      message.update!(gap_counted: false)
    end
  end

  # Se volvió a buscar tras el 👎 y no hubo otra respuesta: ese 👎 ya es definitivo.
  def no_other(portal, message)
    rating_changed(portal, message, final: true)
  end

  def count_down(portal, message)
    record(portal, message, 'not_covered', down_answer(message), count: !message.gap_counted)
    message.update!(gap_counted: true)
  end

  def down_answer(message)
    [message.content, ("👎 #{message.reason}" if message.reason.present?)].compact.join("\n\n")
  end

  def record(portal, message, reason, answer, count: true)
    AssistantGuideGap.record!(account: portal.account, question: message.question, reason: reason,
                              user: message.portal_chat.user, answer: answer, page: PAGE,
                              guide_key: guide_key(portal, message), count: count)
  end

  def guide_key(portal, message)
    return if message.article_ids.blank?

    portal.articles.where(id: message.article_ids.first).pick(Arel.sql("meta->>'guide_key'"))
  end
end
