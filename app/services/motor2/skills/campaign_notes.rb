# frozen_string_literal: true

# «Campaña» (Motor2::Skills::Campaign) — lo que el código reconoce en el mensaje del contacto, sin esperar a la IA:
# la palabra clave (ya lo hizo), que pide tiempo, que solo saluda o agradece, que pide una liga (mandar_liga con la
# dirección exacta), una pregunta de un dato (no lleva la información completa) y «ahorita lo hago» (todavía no).
module Motor2::Skills::CampaignNotes
  STR = Motor2::Tools::STR

  # La nota del turno según lo que dijo (nil: ninguna de estas).
  def message_note
    return keyword_note if keyword_said?
    return Motor2::Skills::CampaignLinks::DID_IT_NOTE if did_it?
    return LATER_NOTE if asks_time?

    greeting_note || link_note || question_note || will_do_note
  end

  private

  def greeting_note
    text = @turn.last_customer.to_s.strip
    return HOLIDAY_NOTE if function.try(:communicate?) && text.match?(HOLIDAY)

    COURTESY_NOTE if text.match?(COURTESY)
  end

  # «¡Igualmente, feliz Navidad!»: se le devuelve (contestaba «¡Con gusto!»). Con pregunta, no: eso se contesta.
  HOLIDAY = /\A(?!.*\?).*\b(?:igualmente|feliz\s+(?:navidad|a[ñn]o|d[ií]a)|felices\s+fiestas|felicidades|pr[oó]spero\s+a[ñn]o)/im
  HOLIDAY_NOTE = 'Te devolvió la felicitación: agradécele y deséale lo mismo en una frase cálida («¡Muchas gracias! Que tú también ' \
                 'tengas felices fiestas 😊»). Nada más: sin preguntas ni avisos.'

  # Solo saluda o agradece: lo de cortesía, sin preguntas ni ligas (la campaña no se empuja).
  COURTESY = /\A[\s¡!.,]*(?:hola|buen[oa]s(?:\s+(?:d[ií]as|tardes|noches))?|qu[eé]\s+tal|(?:muchas\s+|mil\s+)?gracias|ok(?:ay)?|
               perfecto|va|vale|de\s+acuerdo|listo|sale|enterad[oa]|[👍🙏😊🙂👌✅]+)[\s¡!.,😊🙂👍🙏👌✅]*\z/ix
  COURTESY_NOTE = 'Solo saludó o agradeció: contesta en corto («¡Con gusto! 😊» o «¡Hola! 😊 ¿En qué te puedo ayudar?» si es un ' \
                  'saludo sin plática antes) y NADA MÁS: sin preguntas, sin ligas, sin información ni herramientas.'

  # Pide tiempo («¿me das hasta el viernes?», «la próxima semana»): un toque más en esa fecha.
  ASKS_TIME = /\b(?:hasta\s+el|me\s+das|dame|pr[oó]rroga|m[aá]s\s+tiempo|pr[oó]xim[oa]\s+(?:semana|mes|quincena|a[ñn]o)|a\s+fin\s+de\s+mes|
               (?:el|la)\s+(?:mes|a[ñn]o|semana|quincena)\s+que\s+(?:entra|viene)|
               (?:mejor|pero|b[uú]sca\w*|escr[ií]b\w+|h[aá]bla\w*|m[aá]rca\w*|hasta)\s+(?:me\s+)?(?:en|hasta|para)\s+(?:enero|febrero|marzo|abril|
               mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre))\b/xi
  LATER_NOTE = 'Pide tiempo: PRIMERO llama mas_adelante con los días que faltan para esa fecha (sin la herramienta no se le ' \
               'vuelve a escribir) y luego despídete en una frase diciendo que le escribes entonces.'

  def asks_time? = !function.invite? && !function.survey? && @turn.last_customer.to_s.match?(ASKS_TIME)

  # Escribió la palabra clave (REGISTRADO): ya lo hizo. En lo que escribió él, no en la cita de nuestro correo
  # (Motor2::QuoteStrip): «Quiero más información» con la cita «…responde REGISTRADO…» no es que ya lo hizo.
  def keyword_said?
    word = function.goal == 'external' ? function.keyword.to_s.strip : ''
    word.present? && Motor2::QuoteStrip.call(@turn.last_customer).match?(/(?<![\p{L}\p{N}])#{Regexp.escape(word)}(?![\p{L}\p{N}])/i)
  end

  def keyword_note
    "Escribió «#{function.keyword}»: YA lo hizo. Usa ya_lo_hizo y escribe la respuesta que te da. Si además dice que tiene un " \
      'problema para entrar, usa también mandar_liga.'
  end

  # «Ahorita lo hago»: se le espera y se le recuerda cómo avisar (antes le repetía la ficha o le volvía a ofrecer la liga).
  def will_do_note
    return unless %w[external done].include?(function.goal) && will_do?
    return 'Dice que lo hará: usa mandar_liga para que la tenga a la mano y dile en una frase que aquí lo esperas.' if link_pending?

    tell = function.goal == 'external' && function.keyword.present? ? " y que cuando termine te escriba «#{function.keyword}»" : ''
    "Dice que lo hará: contesta SOLO una frase corta: que perfecto#{tell}. Sin datos, ligas ni preguntas."
  end

  # Todavía no tiene la liga: ni con la información ni porque la pidió.
  def link_pending? = Array(function.links).any? && !state['content_sent']

  def relay_label = function.relay_to_person? ? 'tu equipo' : 'el agente que sigue o tu equipo'

  def achieved_note
    return unless state['achieved']

    'YA LO LOGRÓ (confirmó, se registró, compró o pagó): contesta lo que pregunte y nada más; no se lo vuelvas a pedir ni le ofrezcas la ' \
      'liga. Si dice que siempre no, usa no_esta_vez.'
  end

  def future_note
    return nil unless function.asks_future? && state['asked_future']

    'Ya le preguntaste si le escribimos la próxima vez: si contesta eso, usa futuras.'
  end

  # Una pregunta de un dato («¿a qué hora es?», «¿cuánto cuesta?») sin pedir la información: se contesta con la ficha.
  ASKS_INFO = /\b(?:info|informaci[oó]n|detalles?|flyer|folleto|m[aá]s|cu[eé]ntame|m[aá]nd(?:a|e|ame)|env[ií](?:a|e|ame)|p[aá]sa(?:me)?)\b/i

  def concrete_question?
    text = @turn.last_customer.to_s
    text.include?('?') && !text.match?(ASKS_INFO)
  end

  # Una pregunta concreta (hora, costo, lugar…) se contesta con la ficha; la liga no es la respuesta.
  QUESTION_NOTE = 'Hizo una pregunta concreta: contéstala primero con los datos de la ficha (hora, lugar, costo…), en corto. ' \
                  'No contestes solo con la liga: mándala solo si la pide o si ya respondiste y le sirve para seguir.'

  def question_note
    QUESTION_NOTE if concrete_question?
  end

  # «Ahorita lo hago», «mañana lo pago»: todavía no lo hizo.
  WILL_DO = /\b(?:ahorita|al\s+rato|luego|despu[eé]s|m[aá]s\s+tarde|ma[nñ]ana|lo\s+(?:hago|har[eé]|pago|pagar[eé])|voy\s+a|en\s+un\s+momento)\b/i

  def will_do? = @turn.last_customer.to_s.match?(WILL_DO) && !keyword_said?

  # ---------- los toques que escribe la IA ----------

  # La apertura (mensaje 1) y, si no contesta, cada toque persuasivo según su número (Motor2::CampaignPersuasion).
  def attempt_note
    n = @turn.tracking ? @turn.tracking.attempt_count + 1 : 1
    return first_note if n == 1

    total = [@turn.tracking.max_attempts.to_i, n].max
    Motor2::CampaignPersuasion.note(n, total, kind: voice, clicked: clicked?, email: email?, link: email? ? email_link : '')
  end

  # Cómo escribe: Vender productos a clientes que ya no compran, como Reactivar.
  def voice = function.try(:voice) || function.purpose

  def first_note
    return first_email_note if email?

    Motor2::CampaignPersuasion.first(voice)
  end

  def first_email_note
    return 'Es el PRIMER correo: invítalo a contestar la encuesta (es un minuto); las preguntas van solas abajo.' if function.purpose == 'survey'

    "Es el PRIMER correo: lleva todo lo esencial de LA FICHA#{email_link}; una sola invitación a actuar al final."
  end

  def email_link
    main = Array(function.links).find { |l| l['use'] == 'package' }
    main ? " y la liga «#{main['name']}» como [texto del botón](#{main['url']})" : ''
  end

  def clicked? = @turn.tracking.present? && TrackingCampaignClick.exists?(contact_tracking_id: @turn.tracking.id)
end
