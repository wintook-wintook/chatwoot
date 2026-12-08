# frozen_string_literal: true

# Plan-Encuestas — manda una invitación ya creada: el texto con la liga por WhatsApp o correo (Surveys::Delivery). Si no
# salió, queda «pendiente» para mandarla a mano (la liga se copia desde la ficha del cliente).
class Surveys::Sender
  def initialize(invitation)
    @invitation = invitation
  end

  def call
    return unless @invitation.scheduled? || @invitation.pending?
    return @invitation.update!(status: :skipped, note: 'no_contact') unless @invitation.contact

    delivery = Surveys::Delivery.new(@invitation.account, @invitation.contact, conversation: @invitation.case_ticket&.conversation)
    record(delivery.deliver(text, subject: @invitation.survey.name))
  end

  private

  def record(result)
    return @invitation.update!(status: :pending, channel: 'link', note: 'no_channel') if result == :pending

    @invitation.update!(status: :sent, channel: channel(result), sent_at: Time.current, note: nil)
  end

  def channel(result) = { sent: 'whatsapp', email: 'email', pending: 'link' }[result]

  def text
    survey = @invitation.survey
    intro = survey.setting(:intro).presence || I18n.t('surveys.invite.intro', company: @invitation.account.name)
    I18n.t('surveys.invite.text', name: @invitation.contact.name.to_s.split.first.to_s, intro: intro, url: @invitation.url)
  end
end
