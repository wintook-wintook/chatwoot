# frozen_string_literal: true

require 'rails_helper'

# Ofrecer por correo: «Repetir el correo anterior» en un recordatorio, con otro asunto si se quiere.
RSpec.describe TrackingCampaigns::EmailRepeats do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:contact) { create(:contact, account: account, name: 'Mario López', email: 'mario@ejemplo.com') }
  let(:first) { { 'body' => 'Hola {{contacto}}, 20% de descuento', 'files' => [7] } }

  def campaign(emails, kind: 'offer')
    account.tracking_campaigns.create!(name: 'Prueba', engine: '2', status: 'saved', user: admin, inbox: inbox, scheduled_for: Time.current,
                                       email_subject: 'Promoción', brief: { 'kind' => kind },
                                       touches: TrackingCampaigns::Motor2Brief.touches('attempts' => emails.size, 'emails' => emails))
  end

  def tracking_for(camp, number)
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact, additional_attributes: { 'mail_subject' => 'Promoción' })
    create(:contact_tracking, account: account, inbox: inbox, contact: contact, conversation: conversation, tracking_campaign: camp,
                              attempt_count: number - 1, tracking_template: create(:tracking_template, account: account))
  end

  def bodies(camp) = (1..camp.touches['emails'].size).map { |n| TrackingCampaigns::Motor2Brief.email_body(camp, n) }

  def mail_subject_of(tracking)
    message = Messages::MessageBuilder.new(admin, tracking.conversation, { content: 'x', campaign_touch: true }).perform
    mailer = ConversationReplyMailer.new
    allow(ConversationReplyMailer).to receive(:new).and_return(mailer)
    allow(mailer).to receive(:smtp_config_set_or_development?).and_return(true)
    ConversationReplyMailer.email_reply(message).message.subject
  end

  it 'marcada en todos, sale siempre el primero, con sus archivos; lo que tenía escrito se conserva' do
    camp = campaign([first, { 'body' => 'Mío', 'files' => [], 'repeat' => true }, { 'body' => '', 'files' => [], 'repeat' => true }])
    expect(bodies(camp).uniq).to eq([first['body']])
    expect((1..3).map { |n| TrackingCampaigns::EmailFiles.email(camp, n)['files'] }).to eq([[7], [7], [7]])
    expect(camp.touches['emails'][1]).to include('body' => 'Mío', 'repeat' => true)
  end

  it 'repite el anterior, no el primero; sin marcar, todo sigue igual' do
    camp = campaign([first, { 'body' => 'Dos' }, { 'body' => '', 'repeat' => true }, { 'body' => '' }])
    expect(bodies(camp)).to eq([first['body'], 'Dos', 'Dos', nil])
  end

  it 'solo en Ofrecer, y el primero nunca' do
    expect(bodies(campaign([first, { 'body' => 'Dos', 'repeat' => true }], kind: 'invite'))).to eq([first['body'], 'Dos'])
    expect(bodies(campaign([first.merge('repeat' => true)]))).to eq([first['body']])
  end

  it 'con otro asunto sale con ese, con los datos del contacto; vacío, con el de la campaña' do
    camp = campaign([first, { 'repeat' => true }, { 'repeat' => true, 'subject' => '{{contacto}}, ¿viste la promoción?' }, { 'repeat' => true }])
    tracking = tracking_for(camp, 1)
    expect((1..4).map { |n| mail_subject_of(tracking.tap { |t| t.update!(attempt_count: n - 1) }) })
      .to eq(['Promoción', 'Promoción', 'Mario, ¿viste la promoción?', 'Mario, ¿viste la promoción?'])
  end

  # 2026-12-18: cada recordatorio con su asunto aunque no repita el anterior, también en Comunicar.
  it 'un recordatorio que no repite también lleva su propio asunto' do
    camp = campaign([first, { 'body' => 'Dos', 'subject' => 'Último aviso, {{contacto}}' }, { 'body' => 'Tres' }], kind: 'communicate')
    tracking = tracking_for(camp, 1)
    expect((1..3).map { |n| mail_subject_of(tracking.tap { |t| t.update!(attempt_count: n - 1) }) })
      .to eq(['Promoción', 'Último aviso, Mario', 'Promoción'])
  end

  # 2026-12-18: el contacto ya tenía conversación de otra campaña; antes salía con el asunto de aquella.
  it 'en una conversación de una campaña pasada sale con el asunto de esta y lo que siga contesta con ese' do
    tracking = tracking_for(campaign([first]), 1)
    tracking.conversation.update!(additional_attributes: { 'mail_subject' => '¿Cuántas ventas estás perdiendo?' })
    expect(mail_subject_of(tracking)).to eq('Promoción')
    expect(tracking.conversation.reload.additional_attributes['mail_subject']).to eq('Promoción')
  end

  it 'si el anterior lo escribió la IA, le llega el mismo texto (no uno nuevo)' do
    camp = campaign([{ 'body' => '', 'files' => [] }, { 'repeat' => true }, { 'repeat' => true }])
    tracking = tracking_for(camp, 1)
    expect(Motor2::CampaignTouch.text(tracking)).to be_nil
    Motor2::CampaignTouch.ai_text(tracking, 'Hola Mario, lo escribió la IA')
    texts = (1..2).map { |n| Motor2::CampaignTouch.text(tracking.reload.tap { |t| t.update!(attempt_count: n) }) }
    expect(texts).to eq(['Hola Mario, lo escribió la IA'] * 2)
  end

  it 'si el que sigue no lo repite, no se guarda nada' do
    tracking = tracking_for(campaign([{ 'body' => '' }, { 'body' => 'Dos' }]), 1)
    Motor2::CampaignTouch.ai_text(tracking, 'Hola')
    expect(tracking.reload.motor2_state.to_h).not_to have_key('ai_email')
  end
end
