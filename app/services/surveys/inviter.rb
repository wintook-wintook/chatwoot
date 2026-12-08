# frozen_string_literal: true

# Plan-Encuestas — invita a un cliente a contestar una encuesta: crea la invitación con su liga (de dónde salió y a
# quién califica), revisa las reglas contra el cansancio (Surveys::Throttle) y la manda ya o a su hora (SendJob).
#
#   Surveys::Inviter.new(survey, contact, source: ticket, case_ticket: ticket, evaluated_user: user, delay: 120.minutes,
#                        trigger: trigger).call
#   manual: true → no revisa las reglas (la manda alguien a mano) · deliver: false → solo la liga (para copiarla)
class Surveys::Inviter
  OPTIONS = %i[source case_ticket evaluated_user organization_id delay trigger manual deliver].freeze

  def initialize(survey, contact, **options)
    @survey = survey
    @contact = contact
    @options = { delay: 0, manual: false, deliver: true }.merge(options.slice(*OPTIONS))
    @options[:organization_id] ||= contact&.organization_id
  end

  def call
    reason = @options[:manual] ? nil : Surveys::Throttle.new(@survey.account).reason(@survey, @contact, @options[:source])
    invitation = create(reason)
    return invitation if reason || !@options[:deliver]

    if delay.positive?
      Surveys::SendJob.set(wait: delay.seconds).perform_later(invitation.id)
    else
      Surveys::Sender.new(invitation).call
    end
    invitation.reload
  end

  private

  def delay = @options[:delay].to_i

  def create(reason)
    SurveyInvitation.create!(account: @survey.account, survey: @survey, survey_trigger: @options[:trigger], contact: @contact,
                             organization_id: @options[:organization_id], case_ticket: @options[:case_ticket],
                             evaluated_user: @options[:evaluated_user], source: @options[:source],
                             status: reason ? :skipped : :scheduled, note: reason, send_at: delay.seconds.from_now)
  end
end
