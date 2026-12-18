# frozen_string_literal: true

# Campañas con IA — qué quiso decir el contacto en su último mensaje, cuando el modelo lo toma por otra cosa (pruebas con IA
# real, 2026-12-14): las herramientas de la campaña (Motor2::Skills::Campaign) lo consultan antes de hacer caso, y
# Motor2::CampaignChecks lo aplica aunque el modelo no use ninguna. Usa @config, @last_customer, @said_before y #state.
module Motor2::CampaignIntent
  NO_LINK_ASKED = 'No te pidió la liga: contéstale lo que preguntó (si no lo sabes, dilo).'
  LINK_WORDS = /\b(lig|link|enlace|p[aá]gina|regist|inscri|entr[ao]|abr|carg|correo|compr|pag[oau]|d[oó]nde\s+(me|lo|la)|c[oó]mo\s+(le|me|lo|la)\s)/i

  # Preguntó otra cosa («¿qué otros servicios tienen?») y la IA le mandaba la liga en vez de contestar.
  def link_fits? = !Motor2::Skills::QualifyFlow.asking_info?(@last_customer) || @last_customer.to_s.match?(LINK_WORDS)

  # Para «esta vez no»: «¿puedo confirmar después?» es una pregunta, no un no.
  def says_no? = refused? || @last_customer.to_s.match?(/\bno\s+(?:voy\s+a\s+)?(?:puedo|podr\w*|poder)\b/i)

  # «Me interesa» no es «sí voy»: lo dijo claro, o contestó que sí a «¿confirmas?».
  # [[:word:]] y no \w: en Ruby \w no incluye acentos («estaré», «iré»).
  GOING = /(?<![[:word:]])(?:s[ií]\s+(?:voy|vamos|puedo|podemos)|voy|vamos|ir[eé]|iremos|asistir[eé]|asistiremos|confirm(?:o|amos|ad[oa])|
           (?:ah[ií]|all[aá]|all[ií])\s+(?:estar|nos\s+vemos|los\s+veo|te\s+veo)[[:word:]]*|cuent[ae]n?\s+(?:conmigo|con\s+nosotros)|
           ap[uú]nt[ae][[:word:]]*|an[oó]t[ae][[:word:]]*|ap[aá]rt[ae][[:word:]]*|res[eé]rv[ae][[:word:]]*|reg[ií]str[ae][[:word:]]*)(?![[:word:]])/xi
  # «No voy», «creo que sí puedo», «a ver si voy»: todavía no.
  DOUBTS = /(?<![[:word:]])(?:(?:no|tampoco)\s+(?:lo\s+)?(?:voy|vamos|puedo|podemos|podr|s[eé]|creo|ir|asist|confirm)[[:word:]]*|creo|
            quiz[aá]s?|tal\s+vez|a\s+lo\s+mejor|si\s+(?:puedo|voy)\s+te|a\s+ver|depende|despu[eé]s|luego|pensar[[:word:]]*|checar[[:word:]]*|
            revisar[[:word:]]*|preguntar[[:word:]]*)(?![[:word:]])/xi
  ASKED_IF_GOING = /¿[^?]*(?<![[:word:]])(?:vas|vienes|ir[aá]s|asist[[:word:]]+|confirm(?:as?|ar|es|an)|acompañ[[:word:]]+|apart[[:word:]]+|
                    reserv[[:word:]]+|registr[[:word:]]+|apunt[[:word:]]+|anot[[:word:]]+)[^?]*\?/xi
  YES = /\A\W*(?:s[ií]p?|claro|ok(?:ay|ey)?|va|sale|por\s+supuesto|perfecto|dale|seguro|de\s+acuerdo|con\s+gusto)\b/i
  NOT_GOING_YET = '«Me interesa» todavía no es «sí voy»: no lo confirmes. Cuéntale en una frase y pregúntale si confirma su lugar.'

  def going?
    text = @last_customer.to_s
    return false if text.match?(DOUBTS)
    return true if text.exclude?('?') && text.match?(YES) && Array(@said_before).last.to_s.match?(ASKED_IF_GOING)

    text.gsub(/¿?[^¿?.!,]*\?/, '').match?(GOING) # «sí voy, ¿dónde es?» sí; «¿puedo ir?» no
  end

  NOT_A_REFUSAL = 'No pidió que no le escriban: hizo una pregunta. Contéstasela.'

  # ¿De verdad pidió que no le escriban? Una pregunta sin nada de eso no lo es («¿cuándo me entregan mi pedido?»).
  def refused? = !Motor2::Skills::QualifyFlow.asking?(@last_customer) || ContactTrackings::OptOut.refusal?(@last_customer)

  # «No puedo ese día», «no, gracias», «por ahora no»: esta vez no. No es una baja, aunque el modelo la tome así, y se le
  # pregunta si le escribimos la próxima (Invitar, Ofrecer y Reactivar).
  SOFT_NO = /\A\W*(?:(?:lo\s+siento|disculpa|uy|ay|mmm|al\s+final|siempre|mejor|fíjate\s+que|creo\s+que|perdón)\W+)*
             (?:no,?\s+(?:muchas\s+)?gracias\b|gracias,?\s+pero\s+no\b|(?:por\s+)?ahor(?:a|ita)\s+no\b|
             esta\s+vez\s+no\b|no\s+(?:voy\s+a\s+)?(?:puedo|podr[eé]|poder)\s*(?:\z|[.,!]|ir|asistir|es[ea]|esta\s+vez|el\b|por\b)|
             no\s+(?:lo|la|los|las)\s+(?:quiero|necesito)\b|no,?\s+(?:me|nos)\s+interesa\b|
             ya\s+(?:tengo|tenemos|cuento\s+con)\s+(?:a\s+)?(?:quien|quién|alguien|proveedor|t[eé]cnico|uno|una|otro|otra)\b|
             tengo\s+otro\s+compromiso)/xi

  # Contestando una pregunta de la campaña, «ya tengo proveedor» es su respuesta; «no, gracias» sí es que no.
  PLAIN_NO = /\bgracias\b|\binteresa\b|\bahor(?:a|ita)\s+no\b/i

  def answering_lead? = find_skill('lead')&.answering? && !@last_customer.to_s.match?(PLAIN_NO)

  def soft_no?
    return false if answering_lead?

    function = @config.function
    campaign? && function.asks_future? && !state['asked_future'] && @last_customer.to_s.match?(SOFT_NO) &&
      !Motor2::Skills::QualifyFlow.asking?(@last_customer) && !ContactTrackings::OptOut.requested_in?(@last_customer)
  end
end
