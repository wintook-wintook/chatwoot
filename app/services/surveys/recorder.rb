# frozen_string_literal: true

# Plan-Encuestas — guarda una respuesta (de la liga, el QR, la entrevista, WhatsApp…), con sus medidas, y deja que
# Surveys::FollowUp cierre el ciclo (caso de recuperación, reseña o referido).
#
#   Surveys::Recorder.new(survey, { 'rating' => '4', 'why' => 'Tardaron' }, channel: 'link', invitation: inv).call
#   → SurveyResponse (o lanza Surveys::Recorder::Invalid con lo que falta)
class Surveys::Recorder
  class Invalid < StandardError; end

  ATTRS = %i[invitation contact case_ticket evaluated_user organization source created_by legacy_key answered_at].freeze

  def initialize(survey, raw, channel:, **attrs)
    @survey = survey
    @raw = raw.to_h.stringify_keys
    @channel = channel.to_s
    @attrs = attrs.slice(*ATTRS)
    @invitation = attrs[:invitation]
  end

  def call
    raise Invalid, text('closed') if @invitation && !@invitation.open?

    answers = build_answers
    missing = missing_questions(answers)
    raise Invalid, text('missing', questions: missing.pluck('text').join(' · ')) if missing.any?

    response = save!(answers)
    Surveys::FollowUpJob.perform_later(response.id) unless @attrs[:legacy_key]
    response
  end

  private

  def text(key, **args)
    I18n.with_locale(@survey.account.locale.presence || I18n.default_locale) { I18n.t("surveys.errors.#{key}", **args) }
  end

  def missing_questions(answers)
    @survey.questions.select { |q| q['required'] && Surveys::Questions.asked?(q, answers) && answers[q['key']].nil? }
  end

  def build_answers
    @survey.questions.each_with_object({}) do |question, answers|
      next unless Surveys::Questions.asked?(question, answers)

      value = Surveys::Questions.value(question, @raw[question['key']])
      value = nil if question['type'] == 'staff' && staff_ids.exclude?(value)
      answers[question['key']] = { 'text' => question['text'], 'type' => question['type'], 'value' => value } unless value.nil?
    end
  end

  def staff_ids = @staff_ids ||= @survey.account.users.ids

  def save!(answers)
    SurveyResponse.transaction do
      response = SurveyResponse.create!(base_attributes.merge(Surveys::Metrics.call(@survey, answers)).merge(answers: answers))
      @invitation&.update!(status: :answered, answered_at: response.answered_at)
      response
    end
  end

  def base_attributes
    contact = @attrs[:contact] || @invitation&.contact
    { account: @survey.account, survey: @survey, survey_invitation: @invitation, channel: @channel, contact: contact,
      organization: @attrs[:organization] || invitation_organization || contact&.organization, created_by: @attrs[:created_by],
      legacy_key: @attrs[:legacy_key], answered_at: @attrs[:answered_at] || Time.current }.merge(origin_attributes)
  end

  # El caso, a quién califica y de dónde salió: lo que traiga la llamada o, si no, lo de la invitación.
  def origin_attributes
    %i[case_ticket evaluated_user source].index_with { |key| @attrs[key] || @invitation&.public_send(key) }
  end

  def invitation_organization
    id = @invitation&.organization_id
    id && Organization.find_by(id: id)
  end
end
