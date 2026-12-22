# Agente de soporte (docs/agente_soporte_plan.md F8/F9): ¿lo que escribió es «algo no me funciona»?
# «no llega», «no sale», «no contesta», «no me deja», «no aparece», «me salió un error», «falla», «se cayó».
# Con esto Dali revisa (support_check) en lugar de buscar guías, y el chat del Centro de ayuda de Dali entra a soporte.
module Support::ProblemText
  PROBLEM = /
    \bno\s+(?:me\s+|le\s+|les\s+|se\s+|nos\s+)?(?:llega\p{L}*|lleg[oó]|sal(?:e|en|i[oó]|ieron)|env[ií]\p{L}*|recib\p{L}*|
      contest\p{L}*|respond\p{L}*|funcion\p{L}*|jala\p{L}*|sirve\p{L}*|deja\p{L}*|guard\p{L}*|aparec\p{L}*|carga\p{L}*|veo|puedo)\b |
    \b(?:sali[oó]\s+(?:un\s+)?error|marca\s+error|da\s+error|fall[aóo]\p{L}*|se\s+cay[oó]|est[aá]\s+ca[ií]d\p{L}*)
  /xi

  module_function

  def match?(text) = PROBLEM.match?(text.to_s)
end
