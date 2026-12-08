# frozen_string_literal: true

# Plan-Encuestas (2026-12-08) — el diagnóstico de un cliente con todo lo que ha contestado en sus encuestas: cómo está
# (contento, neutral, en riesgo o molesto), lo que le gusta, lo que le molesta, cómo ha cambiado y qué hacer, citando
# sus respuestas. Se guarda en el contacto (additional_attributes['survey_diagnosis']) para no gastar IA cada vez que se
# abre la pestaña; «Analizar de nuevo» lo rehace (sale aviso si hay respuestas nuevas). Lo usa la pestaña Encuestas
# del contacto y Dali (Assistant::SurveyTools#tool_contact_survey_diagnosis).
#
#   Surveys::ContactDiagnosis.new(account: account).stored(contact)   → el guardado o nil
#   Surveys::ContactDiagnosis.new(account: account).call(contact)   → { 'status', 'summary', 'likes', 'dislikes', … } o nil sin IA
class Surveys::ContactDiagnosis < Cases::Ai::BaseService
  KEY = 'survey_diagnosis'
  STATUSES = %w[happy neutral at_risk upset].freeze
  MAX_RESPONSES = 40
  SYSTEM = <<~TEXT
    Eres un analista de experiencia de clientes de una empresa en México. Te doy TODAS las respuestas de encuestas de UN
    cliente (de la más reciente a la más vieja), con la pregunta, su respuesta y la escala (NPS de 0 a 10, satisfacción de
    1 a 5, facilidad de 1 a 7). Haz su diagnóstico, en español claro, sin inventar nada que no esté en sus respuestas.
    Contesta SOLO JSON:
    {"status":"happy|neutral|at_risk|upset","summary":"2 o 3 frases: cómo está con nosotros y por qué",
     "likes":["lo que le gusta (corto)"],"dislikes":["lo que le molesta o falló (corto)"],
     "trend":"cómo han cambiado sus calificaciones en el tiempo (una frase; si solo hay una encuesta, dilo)",
     "actions":["qué debe hacer el equipo, concreto (máximo 3)"],
     "quotes":["1 o 2 frases suyas tal cual, las que más dicen"]}
    happy = calificaciones altas y comentarios buenos; at_risk = bajó o tiene algo pendiente; upset = calificaciones bajas
    o quejas claras. Si no hay comentarios, básate en las calificaciones y dilo.
  TEXT

  def stored(contact)
    data = contact.additional_attributes.to_h[KEY]
    data.is_a?(Hash) ? data.merge('new_responses' => responses(contact).count - data['responses'].to_i) : nil
  end

  def call(contact)
    list = responses(contact).limit(MAX_RESPONSES).to_a
    return nil if list.empty?

    out = chat(system: SYSTEM, user: payload(list), json: true, max_tokens: 900)
    return nil unless out.is_a?(Hash) && out['summary'].present?

    save(contact, clean(out).merge('at' => Time.current.iso8601, 'responses' => responses(contact).count))
  end

  def responses(contact) = SurveyResponse.where(account_id: @account.id, contact_id: contact.id).recent

  private

  def model = AiModels::DALI_ANALYSIS

  def payload(list)
    list.map do |response|
      { encuesta: response.title, fecha: response.answered_at&.to_date&.iso8601, canal: response.channel,
        respuestas: response.answers.to_h.values.map { |a| { pregunta: a['text'], tipo: a['type'], respuesta: a['value'] } },
        comentario: response.comment.presence }.compact
    end.to_json
  end

  def clean(out)
    lists = %w[likes dislikes actions quotes].index_with { |k| Array(out[k]).map { |t| t.to_s.squish.first(300) }.compact_blank.first(5) }
    { 'status' => out['status'].to_s.presence_in(STATUSES) || 'neutral', 'summary' => out['summary'].to_s.squish.first(800),
      'trend' => out['trend'].to_s.squish.first(300) }.merge(lists)
  end

  def save(contact, data)
    contact.update!(additional_attributes: contact.additional_attributes.to_h.merge(KEY => data))
    data.merge('new_responses' => 0)
  end
end
