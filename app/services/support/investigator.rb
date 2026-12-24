# Investigador de soporte (docs/soporte_eficiente_plan.md §6). Para lo que Dali no encontró: LEE y nunca cambia nada.
# El candado está en el sistema, no en las instrucciones del modelo: pide una herramienta de Toolbox y el código decide.
module Support::Investigator
  Denied = Class.new(StandardError) # pidió algo que no está permitido
  LimitReached = Class.new(StandardError) # se acabaron los pasos o el gasto
  NotReady = Class.new(StandardError) # falta el rol de solo lectura en la base

  # Por qué no se pudo, para decirlo en palabras (support.investigator.errors.*); lo demás es «failed».
  REASONS = { 'Support::Investigator::Denied' => 'no_company', 'Support::Investigator::LimitReached' => 'limit',
              'Support::Investigator::NotReady' => 'not_ready', 'Support::Investigator::Model::Unavailable' => 'ai_unavailable' }.freeze
end
