# frozen_string_literal: true

# Informes › Análisis de conversaciones — quién puede qué (la pantalla y Dali usan lo mismo):
#   - quien ve Mi negocio (administrador, Supervisor, Consulta o autorizado): el equipo, cualquier persona y comparar;
#   - cualquier otro usuario: solo sus propias conversaciones («Tu análisis»).
# Además: la IA de «Análisis de conversaciones» prendida y OpenAI disponible.
class Cases::Ai::ReviewAccess
  MODES = %w[team user compare].freeze

  def initialize(account, user)
    @account = account
    @user = user
  end

  def manager? = CaseSetting.for_account(@account).business_summary_visible_to?(@user)

  # nil si puede; si no, el texto de por qué no.
  def refusal(mode, user_id)
    return 'Elige qué analizar.' unless MODES.include?(mode)
    return 'Solo puedes analizar tus propias conversaciones.' if !manager? && (mode != 'user' || user_id.to_i != @user.id)

    unless CaseAiConfig.for_account(@account).active?(:conversation_analysis)
      return 'La IA de «Análisis de conversaciones» está apagada. Un administrador la prende en Ajustes › Casos y etapas › ' \
             'Inteligencia artificial.'
    end

    'Falta configurar la integración de OpenAI.' unless Kontrolya::AiTrial.available?(@account)
  end

  # A quién puede elegir: todos los del equipo (quien ve Mi negocio) o solo él.
  def people
    users = manager? ? @account.users.order(:name) : [@user]
    users.map { |u| { id: u.id, name: u.available_name } }
  end
end
