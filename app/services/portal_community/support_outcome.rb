# Soporte eficiente · F3 (docs/soporte_eficiente_plan.md): «Ya quedó» / «Sigue igual» después de un diagnóstico en el chat
# de Dali. Lo decide el código, no el modelo, y solo si la última respuesta traía esos botones.
#   choices(session)      → los botones, si la revisión encontró algo y sigue abierta
#   reply(history, text)  → «Ya quedó»: la cierra como resuelta y aprende la solución
#                           «Sigue igual» la primera vez: nil y still? (Dali vuelve a revisar); la segunda: ofrece a una persona
class PortalCommunity::SupportOutcome
  SCOPE = 'portal_community.chat.outcome'.freeze
  THANKS = 'gracias|muchas gracias|listo|perfecto|excelente'.freeze
  WORKED = /\A(?:s[ií][\s,]+)?(?:ya (?:qued[oó]|funciona|funcion[oó]|sirve)|resuelto|solucionado)(?:[\s,.!]+(?:#{THANKS}))*[\s.!]*\z/i
  STILL = /\A(?:no[\s,]+)?sigue (?:igual|fallando|sin funcionar)[\s.!]*\z/i
  RETRIES = 1 # «Sigue igual» que Dali vuelve a revisar antes de ofrecer a una persona

  attr_reader :still

  alias still? still

  def initialize(chat:, user:, handoff:)
    @chat = chat
    @user = user
    @handoff = handoff
  end

  # Un vistazo de varias bandejas todavía no es un diagnóstico.
  def choices(session)
    return [] unless session&.open? && session.causes.any?

    [t(:worked), t(:still)]
  end

  def reply(history, text)
    session = asked_about(history.last)
    return unless session

    answer = text.to_s.squish
    return worked(session) if answer == t(:worked) || answer.match?(WORKED)

    still_failing(session) if answer == t(:still) || answer.match?(STILL)
  end

  private

  def t(key, **) = I18n.t("#{SCOPE}.#{key}", **)

  # La revisión de la que se preguntó: suya, de la empresa de la que hablan y que todavía pueda terminar.
  def asked_about(last)
    return unless last&.role == 'assistant' && last.choices.to_a.include?(t(:worked))

    session = last.support_session
    session if session&.awaiting?(@user, @chat.support_account_id)
  end

  # Ya se investigó a fondo (docs/dali_investiga_en_la_platica_plan.md I4): volver a revisar no va a encontrar más.
  def investigated?(session) = SupportInvestigation.exists?(support_session_id: session.id)

  def worked(session)
    session.resolve!(finding_code: session.solved_code)
    { content: t(:thanks), choices: [] }
  end

  def still_failing(session)
    session.still_failing!
    @still = session
    return if (session.still_failing_count <= RETRIES && !investigated?(session)) || !@handoff.available?

    { content: "#{t(:still_again)}\n\n#{@handoff.offer[:ask]}", choices: @handoff.offer[:choices] }
  end
end
