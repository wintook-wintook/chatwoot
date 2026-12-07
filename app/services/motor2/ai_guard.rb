# frozen_string_literal: true

# Aviso rojo «la IA está detenida» (Kontrolya::AiHealth) en los agentes Motor 2.0: sin llave deja la causa para el
# aviso; sin saldo o con la llave mala (en la pausa) no llama a OpenAI. Va aparte de Motor2::Runner por su tamaño.
module Motor2::AiGuard
  STOPPED = 'IA detenida: OpenAI sin saldo o con la llave inválida.'

  def call
    return Motor2::Runner::Result.new(error: 'La cuenta no tiene OpenAI configurado.', trace: {}) if ai_key_missing?
    return Motor2::Runner::Result.new(error: STOPPED, trace: {}) if ai_blocked?

    super
  end
end
