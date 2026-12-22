# Del foro al chat de soporte (docs/foro_a_chat_soporte_plan.md, F0): ¿este comentario del foro suena a un problema de
# la cuenta de quien lo escribe? Entonces se le invita, solo a esa persona, a revisarlo en el chat «Pregúntale», donde
# Dali sí revisa su cuenta sin que otros vean sus datos (agente de soporte). El foro es público: ahí no se revisa nada.
#   D3: solo en el Centro de ayuda de Dali (el único donde el chat revisa cuentas), con la sesión del panel y el chat
#       prendido (si no, no habría a dónde mandarlo).
# docs/preguntas_de_mi_cuenta_plan.md F2: la detección es Support::AccountText (falla, pregunta sobre su cuenta o liga
# a una conversación); kind dice cuál de los dos avisos (D4): 'problem' o 'account'. Sin OpenAI por comentario.
module PortalCommunity::SupportHint
  module_function

  def kind(portal, visitor, text)
    return unless portal.dali_portal? && visitor&.user_id.present? && portal.community_enabled?(:chat)

    found = Support::AccountText.kind(text)
    return if found.nil?

    found == :problem ? 'problem' : 'account'
  end

  def show?(portal, visitor, text) = kind(portal, visitor, text).present?

  # Moderación (marca en todos los portales): falla o pregunta sobre la cuenta de quien escribe.
  def problem?(text) = Support::AccountText.match?(text)
end
