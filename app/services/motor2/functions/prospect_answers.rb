# frozen_string_literal: true

# «Atención a prospectos» — lo que manda su asistente, limpio: solo las llaves que conoce la función
# (Motor2::Functions::Prospects), con tope. Es lo que se guarda en motor2['answers'].
module Motor2::Functions::ProspectAnswers
  P = Motor2::Functions::Prospects

  module_function

  def call(raw)
    raw = Motor2::Sanitizer.plain(raw)
    out = P::TEXTS.index_with { |k| raw[k].to_s.strip.first(1000) }
    P::IDS.each { |k| out[k] = raw[k].to_s.strip.presence&.to_i }
    P::BOOLEANS.each { |k| out[k] = boolean(raw, k) }
    out.merge!(lists(raw), rows(raw), extras(raw))
    out.merge(qualify(raw)).compact
  end

  def boolean(raw, key) = raw.key?(key) ? ActiveModel::Type::Boolean.new.cast(raw[key]) || false : key == 'only_prospects'

  # Al calificar (2026-12-10). Sin estas llaves (agentes de antes) quedan fuera y se lee `objective`.
  def qualify(raw)
    out = {}
    out['qualify_actions'] = Array(raw['qualify_actions']).map(&:to_s) & P::ACTIONS if raw.key?('qualify_actions')
    out['qualify_handoff'] = ActiveModel::Type::Boolean.new.cast(raw['qualify_handoff']) || false if raw.key?('qualify_handoff')
    out
  end

  # Lo de «Cómo platica» y lo que comparten los tres agentes (Motor2::Functions::Extras).
  def extras(raw) = Motor2::Functions::ProspectRules.sanitize(raw).merge(Motor2::Functions::Extras.sanitize(raw))

  def lists(raw)
    { 'question_list' => Array(raw['question_list']).map { |q| q.to_s.squish.first(300) }.compact_blank.first(P::MAX_QUESTIONS),
      'appointment_user_ids' => Array(raw['appointment_user_ids']).map(&:to_i).select(&:positive?).uniq,
      'unit_type_ids' => Array(raw['unit_type_ids']).map(&:to_i).select(&:positive?).uniq.first(20),
      'required_contact' => Array(raw['required_contact']).map(&:to_s) & P::CONTACT_FIELDS.keys }
  end

  def rows(raw)
    { 'qualify' => Array(raw['qualify']).filter_map { |q| qualify_row(Motor2::Sanitizer.plain(q)) },
      'objections' => Array(raw['objections']).filter_map { |o| objection_row(Motor2::Sanitizer.plain(o)) }.first(P::MAX_OBJECTIONS) }
  end

  def qualify_row(row)
    return unless P::QUESTIONS.key?(row['key'])

    { 'key' => row['key'], 'on' => ActiveModel::Type::Boolean.new.cast(row['on']) || false, 'text' => row['text'].to_s.strip.first(300) }
  end

  def objection_row(row)
    objection = row['objection'].to_s.strip.first(300)
    answer = row['answer'].to_s.strip.first(800)
    { 'objection' => objection, 'answer' => answer } if objection.present? && answer.present?
  end
end
