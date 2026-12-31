# frozen_string_literal: true

# «Atención a prospectos» › el paso al asesor (2026-12-24, para cualquier giro). Tres respuestas nuevas del asistente; sin
# contestar, todo queda como siempre:
#   contact_time    cuándo pide los datos de required_contact, UNA sola vez y después de contestar lo que preguntó
#                   (si no los da, no insiste y sigue):
#                     start     en su primera respuesta (después de saludar)
#                     interest  cuando muestra interés en algo concreto
#                     before    antes de pasarlo a un asesor o de confirmar su cita
#                     never     no los pide; si los da, los guarda
#                   vacío = al calificarlo, y no lo califica hasta que los dé
#   pass_when       además de «pide una persona o se molesta», qué pedidos pasan a un asesor («una cotización, un descuento…»)
#   after_handoff   keep = al pasarlo sigue contestando hasta que el asesor le escriba (Motor2::Skills::QualifyPass);
#                   share = no lo pasa: le da el contacto y sigue (Motor2::Functions::ProspectInform);
#                   vacío = se despide y deja de contestar
# Lo incluye Motor2::Functions::Prospects; la plática la lleva Motor2::Skills::QualifyPass.
module Motor2::Functions::ProspectAdvisor
  CONTACT_TIMES = %w[start interest before never].freeze
  AFTER_HANDOFF = %w[keep share].freeze

  def contact_time = answer(:contact_time).presence_in(CONTACT_TIMES)

  def keeps_attending? = answer(:after_handoff) == 'keep'

  # Cuándo pasarlo a una persona (lo de «pide una persona» lo dice CÓMO PLATICAS).
  def handoff_when
    asked = answer(:pass_when).to_s.squish.presence
    [super, ("pide algo de esto, que solo resuelve un asesor: #{asked} (pásalo en ese mismo mensaje, sin preguntarle si quiere)" if asked)]
      .compact.join('; o ')
  end

  LIGHT = %w[una uno unos unas los las del por para con que algo alguna algun sus mas].freeze

  # Cuál de los pedidos de pass_when trae el mensaje («una cotización, un descuento o el plano» son tres): todas sus palabras
  # que pesan, o nil.
  def advisor_topic(said)
    said = UnitSales::AgentSearch.plain(said)
    topics = answer(:pass_when).to_s.split(/[,;\n]|\s+[ou]\s+/).map(&:squish)
    topics.find { |topic| topic_words(topic).presence&.all? { |w| said.match?(UnitSales::Words.pattern(w)) } }
  end

  def topic_words(topic) = UnitSales::AgentSearch.plain(topic).split.select { |w| w.size >= 3 && LIGHT.exclude?(w) }

  # Los datos que faltan, en palabras («correo», «empresa»). `noted` = lo que dio con actualizar_contacto (en el chat de
  # prueba no se guarda en el contacto). asked: ya se los pidió una vez (con contact_time no se insiste).
  def missing_contact(contact, noted = {}, asked: false)
    return [] if contact_time == 'never' || (contact_time && asked)

    super(contact, noted)
  end

  ASKS = { 'nombre' => 'nombre', 'correo' => 'correo', 'empresa' => 'empresa', 'ciudad' => 'ciudad' }.freeze

  # «¿Me compartes tu nombre y tu ciudad?»
  def contact_question(missing)
    formal = config.tone == 'usted'
    data = missing.map { |field| "#{formal ? 'su' : 'tu'} #{ASKS.fetch(field, field)}" }
    "¿Me #{formal ? 'comparte' : 'compartes'} #{data.to_sentence(last_word_connector: ' y ', two_words_connector: ' y ')}?"
  end

  private

  def contact_block
    return super if contact_time.nil? || required_contact.empty?

    data = required_contact.map { |f| Motor2::Functions::Prospects::CONTACT_FIELDS[f] }.join(', ')
    save = 'Si los da, guárdalos con actualizar_contacto.'
    return "DATOS DEL CLIENTE (#{data}): NO se los pidas. #{save}" if contact_time == 'never'

    "DATOS DEL CLIENTE (#{data}): se piden UNA sola vez, cuando el sistema te lo indique; no los pidas por tu cuenta ni " \
      "insistas, y nunca en lugar de contestar lo que preguntó. #{save}"
  end
end
