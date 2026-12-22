# Preguntas sobre mi cuenta (docs/preguntas_de_mi_cuenta_plan.md F0): ¿lo que escribió es de SU cuenta?
#   :problem   algo le falla («no me llegan…»): Support::ProblemText, como siempre
#   :account   pregunta qué tiene o cómo está algo de su cuenta: «¿cuáles son mis canales de WhatsApp?»,
#              «¿cuántas campañas tengo?», «canales de whatsapp en esta cuenta» (D1: mi/mis/nuestro/tengo/esta cuenta +
#              una cosa de la cuenta, con los errores de dedo comunes); o pide revisarla: «¿puedes dar un diagnóstico del
#              canal de WhatsApp?», «revisa las campañas» (diagnóstico/revisa/checa/verifica/analiza + una cosa de la cuenta)
#   :link      pega la liga de una conversación (…/conversations/407) (D5)
#   nil        lo demás, y las de uso («¿cómo conecto mi WhatsApp?», «¿qué es una campaña?»): a los artículos (D2)
# Sin OpenAI: listas de palabras, como ProblemText.
module Support::AccountText
  OWN = /\b(?:mis?|m[ií]os?|nuestr[oa]s?|tengo|tenemos|est[ae]\s+cu?e+n?ta|mi\s+cu?e+n?ta|la\s+cu?e+n?ta)\b/i
  THINGS = /\b(?:
    can(?:al|ales|les|als)|cales|bandejas?|bandjas|inbox(?:es)?|
    w(?:h)?ats?\p{L}*|wa|wasap|guasap|correos?|e-?mails?|telegram|instagram|facebook|messenger|tiktok|
    campa[ñn]as?|campanas|agentes?|usuarios?|equipos?|plantillas?|contactos?|conversaci[oó]n(?:es)?|
    cu?e+n?ta|plan|licencias?|n[uú]meros?|automatizaci[oó]n(?:es)?|reglas?|bots?|embudos?|etiquetas?
  )\b/xi
  REVIEW = /\b(?:diagn[oó]stic\p{L}*|revis\p{L}*|chec\p{L}*|verific\p{L}*|anali[zc]\p{L}*|audit\p{L}*)\b/i
  # D2: preguntas de uso («cómo / dónde / qué es…») van a los artículos, salvo que traigan una falla.
  HOW_TO = /\A[\s¿¡"']*(?:c[oó]mo|d[oó]nde|qu[eé]\s+(?:es|son|significa)|para\s+qu[eé]|se\s+puede|puedo|es\s+posible)\b/i
  LINK = %r{/conversations/\d+}

  module_function

  def kind(text)
    text = text.to_s
    return :problem if Support::ProblemText.match?(text)
    return :link if LINK.match?(text)
    return if HOW_TO.match?(text)

    :account if (OWN.match?(text) || REVIEW.match?(text)) && THINGS.match?(text)
  end

  def match?(text) = kind(text).present?
end
