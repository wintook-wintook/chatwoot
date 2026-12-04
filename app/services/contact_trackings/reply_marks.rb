# frozen_string_literal: true

# ================================================================================
# LAS MARCAS DEL MOTOR EN EL MENSAJE AL CLIENTE (03/12/2026, conv. 72 de SSUSA)
# ================================================================================
# El motor agrega al texto la #etiqueta de la rama (dispara automatizaciones «el mensaje contiene
# #…») y la base de conocimiento firma con «_Nombre de la hoja_». El cliente de SSUSA las veía
# («#solicita_servicio», «_Servicio Gruas_»). Con [OPCIONES] sin_etiqueta / sin_hoja (AgentOptions)
# se quitan justo antes de enviar; la rama y la fuente siguen en la traza del mensaje.
# Sin esas opciones el texto sale igual que siempre.
# ================================================================================
module ContactTrackings::ReplyMarks
  SHEET_LINE_RE = /^[ \t]*_[^_\n]{1,120}_[ \t]*$/

  module_function

  def clean(tracking, text)
    opciones = ContactTrackings::AgentOptions.for(tracking)
    return text if text.blank? || opciones.empty?

    limpio = text.to_s
    limpio = without_tags(tracking, limpio) if opciones.include?('sin_etiqueta')
    limpio = limpio.gsub(SHEET_LINE_RE, '') if opciones.include?('sin_hoja')
    limpio.gsub(/[ \t]+$/, '').gsub(/\n{3,}/, "\n\n").strip
  end

  # Solo las etiquetas de las ramas del agente: otro «#» del texto (un folio «#123») se queda.
  def without_tags(tracking, text)
    etiquetas = ContactTrackings::RouteMap.parse(tracking.complementary_prompt.to_s).routes.filter_map(&:hashtag).uniq
    etiquetas.reduce(text) { |texto, etiqueta| texto.gsub(/(?<![\w#])#{Regexp.escape(etiqueta)}(?!\w)/i, '') }
  end
end
