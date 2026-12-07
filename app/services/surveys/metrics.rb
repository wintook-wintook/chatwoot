# frozen_string_literal: true

# Plan-Encuestas — las medidas de una respuesta: NPS, satisfacción (1–5), esfuerzo (1–7), su banda, si fue baja, el
# comentario (las abiertas juntas) y a quién del equipo califica la pregunta «¿quién te atendió?».
module Surveys::Metrics
  module_function

  def call(survey, answers)
    nps = first_value(answers, 'nps')
    csat = first_value(answers, 'rating')
    { nps: nps, csat: csat, ces: first_value(answers, 'ces'), band: band(nps, csat),
      low: low?(survey, answers), comment: comment(answers) }.merge(staff(answers))
  end

  def first_value(answers, type) = answers.values.find { |a| a['type'] == type }&.dig('value')

  # NPS: promotor 9–10, pasivo 7–8, detractor 0–6. Si no hay NPS, la satisfacción: buena 4–5, regular 3, mala 1–2.
  def band(nps, csat)
    return { true => 'promoter', false => (nps >= 7 ? 'passive' : 'detractor') }[nps >= 9] if nps
    return unless csat

    { 5 => 'good', 4 => 'good', 3 => 'neutral' }.fetch(csat.to_i, 'bad')
  end

  def band_of(nps: nil, csat: nil) = band(nps, csat)

  def low?(survey, answers)
    answers.any? do |key, answer|
      question = survey&.question(key)
      question ? Surveys::Questions.low?(question, answer['value']) : false
    end
  end

  def comment(answers)
    texts = answers.values.select { |a| a['type'] == 'open' }.pluck('value')
    texts.join("\n").presence
  end

  def staff(answers)
    id = first_value(answers, 'staff')
    id ? { evaluated_user_id: id } : {}
  end
end
