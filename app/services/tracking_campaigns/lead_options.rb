# frozen_string_literal: true

# Campaña con IA · Conseguir prospectos (kind appointments; antes «Generar citas», 2026-12-17) — «Cuando le interesa»:
#   brief['lead'] = { 'ask' => true, 'questions' => ['¿Qué necesitas?', …≤4],   hacerle unas preguntas
#                     'opportunity' => true, 'case_type_id' => 8, 'user_id' => 3 }   crear la oportunidad
# Las preguntas las lleva Motor2::Skills::Lead, solo después de que mostró interés; la oportunidad la crea
# TrackingCampaigns::LeadOpportunity al pasarlo a una persona o al agendar. Una campaña sin `lead` (las de antes) sigue igual.
# 2026-12-18: también Ofrecer y Vender productos (kind offer), apagado hasta que se prende en «Cuando le interesa».
module TrackingCampaigns::LeadOptions
  KIND = 'appointments'
  KINDS = [KIND, 'offer'].freeze
  MAX_QUESTIONS = 4
  MAX_LENGTH = 160

  module_function

  def kind?(kind) = KINDS.include?(kind.to_s)

  def sanitize(raw)
    return nil unless raw.is_a?(Hash)

    raw = raw.deep_stringify_keys
    { 'ask' => flag(raw['ask']), 'questions' => questions(raw['questions']), 'opportunity' => flag(raw['opportunity']),
      'case_type_id' => raw['case_type_id'].presence&.to_i, 'user_id' => raw['user_id'].presence&.to_i }.compact
  end

  # Con sus signos: el motor revisa que el mensaje termine con la pregunta tal cual.
  def questions(list)
    Array(list).map { |q| q.to_s.squish.first(MAX_LENGTH) }.compact_blank.uniq(&:downcase).first(MAX_QUESTIONS)
               .map { |q| q.include?('?') ? "¿#{q.sub(/\A¿/, '')}" : "¿#{q.delete_suffix('.')}?" }
               .map { |q| q.sub(/\A¿(?=.*¿)/, '') }
  end

  # Los tipos de oportunidad de venta, en el orden de la empresa (el primero es el de inicio).
  def types(account) = account.case_types.active.where(case_class: :commercial).order(:position, :id)

  # Una campaña nueva que arma el Constructor: lo mismo que pone la pantalla.
  def starter(account, list)
    asks = questions(list).presence || ['¿Qué es lo que necesitas?', '¿Para cuándo lo necesitas?']
    opportunity = TrackingCampaigns::LeadOpportunity.case_type(account, nil).present?
    { offer_goal: 'appointment', email_choices: { book: true, doubts: true, no: true },
      lead: { ask: true, questions: asks, opportunity: opportunity } }
  end

  def flag(value) = ActiveModel::Type::Boolean.new.cast(value) || false
end
