# frozen_string_literal: true

# Plan-Encuestas › sin agente (2026-12-09): el cliente escribe después de que se le mandó una encuesta y ningún agente
# listo lo atiende en esa conversación → la persona asignada ve una nota (una vez por encuesta y conversación) para que
# sepa que puede ser por la encuesta. Con agente, lo atiende el agente (Motor2::Skills::SurveyInvites).
#
#   Surveys::ReplyNote.call(message)   (Surveys::ReplyNoteJob, un minuto después del mensaje)
module Surveys::ReplyNote
  WINDOW = 3.days
  KEY = 'survey_noted'

  module_function

  def call(message)
    conversation = message.conversation
    contact = conversation&.contact
    return unless contact && conversation.account.capability?(:surveys) && !agent?(conversation)

    invitation = open_invitation(conversation, contact)
    return unless invitation

    note!(conversation, invitation)
  end

  def open_invitation(conversation, contact)
    noted = Array(conversation.additional_attributes.to_h[KEY])
    SurveyInvitation.where(account_id: conversation.account_id, contact_id: contact.id, status: %i[sent pending], sent_at: WINDOW.ago..)
                    .where.not(id: noted).order(sent_at: :desc).find(&:open?)
  end

  # Un agente listo (Motor 2.0) lo atiende en esta conversación.
  def agent?(conversation)
    ContactTracking.joins(:tracking_template).where(conversation_id: conversation.id, status: Motor2::InboxRouter::LIVE)
                   .exists?(tracking_templates: { engine: Motor2::ENGINE })
  end

  def note!(conversation, invitation)
    ago = ActionController::Base.helpers.time_ago_in_words(invitation.sent_at, locale: :es)
    content = I18n.t('surveys.reply_note', survey: invitation.survey.name, ago: ago, url: invitation.url)
    conversation.messages.create!(account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :outgoing,
                                  private: true, content: content)
    attrs = conversation.additional_attributes.to_h
    conversation.update!(additional_attributes: attrs.merge(KEY => Array(attrs[KEY]) | [invitation.id]))
  end
end
