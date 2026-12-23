# Agente de soporte · F5: ¿la cuenta tiene IA con la que contesten sus agentes?
#   Support::AiAccountStatus.findings(account) → [Support::Finding]
# Primero la falla guardada de la última llamada a OpenAI (Kontrolya::AiHealth: sin saldo, llave mala, la de Kontrolya
# falló); si no hay, de dónde sale la IA (Kontrolya::AiCourtesy: su OpenAI, cortesía con sus días y su tope, o nada).
module Support::AiAccountStatus
  AI_WHERE = 'Ajustes › Integraciones › OpenAI'.freeze

  module_function

  AI_CAUSES = {
    'no_credits' => ['Tu cuenta de OpenAI se quedó sin saldo', 'Mientras no tenga saldo, ningún agente IA contesta.',
                     'Recarga saldo en platform.openai.com › Billing; la IA vuelve sola en unos minutos.'],
    'invalid_key' => ['La llave de OpenAI ya no sirve', 'Pudo haberse borrado o cambiado en OpenAI.',
                      'Pon una llave vigente de OpenAI.'],
    'platform' => ['Falló la IA que te presta Kontrolya', 'No es algo que tú hayas hecho.',
                   'Levanta un caso a soporte: lo revisamos nosotros.']
  }.freeze

  def findings(account)
    cause = Kontrolya::AiHealth.current(account).to_h['cause']
    if (texts = AI_CAUSES[cause])
      return [Support::Finding.new(code: "ai_agent.ai.#{cause}", status: 'fail', title: texts[0], detail: texts[1],
                                   action: texts[2], where: (AI_WHERE unless cause == 'platform'))]
    end

    [courtesy_finding(Kontrolya::AiCourtesy.courtesy(account))]
  end

  def courtesy_finding(courtesy)
    case courtesy[:state]
    when 'own' then Support::Finding.new(code: 'ai_agent.ai.own', status: 'ok', title: 'La IA usa tu propia cuenta de OpenAI')
    when 'active' then courtesy_active(courtesy)
    when 'used'
      Support::Finding.new(code: 'ai_agent.ai.courtesy_ended', status: 'fail', title: 'Terminaron tus días de IA de cortesía',
                           detail: 'Sin OpenAI conectado, ningún agente IA contesta.', action: 'Conecta tu cuenta de OpenAI.', where: AI_WHERE)
    else
      Support::Finding.new(code: 'ai_agent.ai.none', status: 'fail', title: 'Tu cuenta no tiene IA',
                           detail: 'Sin IA, ningún agente IA contesta.',
                           action: 'Conecta tu cuenta de OpenAI, o activa una vez la IA de cortesía (lo hace el Administrador).', where: AI_WHERE)
    end
  end

  def courtesy_active(courtesy)
    if courtesy[:paused]
      return Support::Finding.new(code: 'ai_agent.ai.daily_limit', status: 'fail', title: 'Llegaste al tope de hoy de la IA de cortesía',
                                  detail: 'Mañana vuelve a contestar.', action: 'Para no tener tope, conecta tu cuenta de OpenAI.', where: AI_WHERE)
    end

    days = courtesy[:days_left].to_i
    Support::Finding.new(code: 'ai_agent.ai.courtesy', status: days <= 3 ? 'warn' : 'ok',
                         title: "Usas la IA de cortesía: #{days == 1 ? 'queda 1 día' : "quedan #{days} días"}",
                         action: ('Conecta tu cuenta de OpenAI antes de que se terminen.' if days <= 3), where: (AI_WHERE if days <= 3))
  end
end
