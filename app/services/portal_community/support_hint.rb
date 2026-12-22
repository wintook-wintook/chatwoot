# Del foro al chat de soporte (docs/foro_a_chat_soporte_plan.md, F0): ¿este comentario del foro suena a un problema de
# la cuenta de quien lo escribe? Entonces se le invita, solo a esa persona, a revisarlo en el chat «Pregúntale», donde
# Dali sí revisa su cuenta sin que otros vean sus datos (agente de soporte). El foro es público: ahí no se revisa nada.
#   D3: solo en el Centro de ayuda de Dali (el único donde el chat revisa cuentas), con la sesión del panel y el chat
#       prendido (si no, no habría a dónde mandarlo). La detección es la misma del chat (Support::ProblemText).
module PortalCommunity::SupportHint
  module_function

  def show?(portal, visitor, text)
    portal.dali_portal? && visitor&.user_id.present? && portal.community_enabled?(:chat) && problem?(text)
  end

  def problem?(text) = Support::ProblemText.match?(text)
end
