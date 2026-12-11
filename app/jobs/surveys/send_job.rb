# frozen_string_literal: true

# Plan-Encuestas — manda a su hora la invitación programada (disparador con espera).
class Surveys::SendJob < ApplicationJob
  queue_as :low

  def perform(invitation_id)
    invitation = SurveyInvitation.find_by(id: invitation_id)
    Surveys::Sender.new(invitation).call if invitation
  end
end
