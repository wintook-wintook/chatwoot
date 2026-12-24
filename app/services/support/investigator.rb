# Investigador de soporte (docs/soporte_eficiente_plan.md §6). Para lo que Dali no encontró: LEE y nunca cambia nada.
# El candado está en el sistema, no en las instrucciones del modelo: pide una herramienta de Toolbox y el código decide.
module Support::Investigator
  Denied = Class.new(StandardError) # pidió algo que no está permitido
  LimitReached = Class.new(StandardError) # se acabaron los pasos o el gasto
  NotReady = Class.new(StandardError)    # falta el rol de solo lectura en la base
end
