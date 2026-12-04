# frozen_string_literal: true

# ================================================================================
# [OPCIONES] DEL AGENTE (03/12/2026, conv. 72 de SSUSA)
# ================================================================================
# Ajustes del motor que un agente pide en su Entrenamiento, uno por renglón. Sin la sección, o
# sin el renglón, el motor hace lo de siempre (los demás agentes no cambian):
#
#   [OPCIONES]
#   sin_etiqueta   el mensaje al cliente no lleva la #etiqueta de la rama (ReplyMarks). ⚠ Las
#                  automatizaciones «el mensaje contiene #…» dejan de dispararse en este agente.
#   sin_hoja       no lleva el renglón «_Nombre de la hoja_» con que la base de conocimiento firma
#   conteos        «¿cuántas unidades tienes?» con una {{hoja:}} de preguntas: el número lo cuenta
#                  Ruby en la hoja (SheetQueryService), no la búsqueda por parecido, que no
#                  encontraba ninguna fila y el modelo contestaba el saludo
#
# Puede ir con guion o con una explicación después: «- sin_hoja: no mostrar la hoja».
# ================================================================================
module ContactTrackings::AgentOptions
  SECTION_RE = /^[ \t]*\[[ \t]*OPCIONES[ \t]*\][ \t]*\n(.*?)(?=^[ \t]*\[[^\]\n]+\]|\z)/mi
  KNOWN = %w[sin_etiqueta sin_hoja conteos].freeze

  module_function

  def for(tracking)
    texto = tracking&.complementary_prompt.to_s[SECTION_RE, 1].to_s
    texto.lines.filter_map { |linea| linea[/\A[\s\-•*]*([a-z_]+)/i, 1]&.downcase }.select { |opcion| KNOWN.include?(opcion) }
  end

  def on?(tracking, opcion)
    self.for(tracking).include?(opcion.to_s)
  end
end
