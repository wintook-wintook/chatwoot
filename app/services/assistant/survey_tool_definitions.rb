# frozen_string_literal: true

# Asistente (Dali) — Plan-Encuestas: los resultados de las encuestas. Lo que hace vive en Assistant::SurveyTools.
module Assistant::SurveyToolDefinitions
  D = Assistant::ToolDefinitions

  ALL = [
    D.fn('survey_summary', 'Cómo nos califican los clientes (módulo Encuestas): NPS, satisfacción, facilidad, por persona del ' \
                           'equipo y por encuesta, los temas de los comentarios (de qué se quejan) y la recuperación de las ' \
                           'calificaciones bajas. Úsala con «¿cómo nos califican?», «¿qué técnico sale mejor calificado?», ' \
                           '«¿de qué se quejan los clientes?», «¿cómo va el NPS?».',
         { period: { type: 'string', enum: %w[week month quarter year], description: 'month = últimos 30 días (por omisión)' } }),
    D.fn('contact_survey_diagnosis', 'Diagnóstico de UN cliente con todo lo que ha contestado en sus encuestas: cómo está con ' \
                                     'nosotros (contento, neutral, en riesgo, molesto), qué le gusta, qué le molesta, cómo ' \
                                     'ha cambiado y qué hacer. «¿Cómo está Ana según sus encuestas?», «analiza las encuestas ' \
                                     'de este cliente». Primero encuentra el contacto (su id).',
         { contact_id: D.int('El id del contacto'), refresh: { type: 'boolean', description: 'true para rehacerlo aunque haya uno' } },
         %w[contact_id])
  ].freeze
end
