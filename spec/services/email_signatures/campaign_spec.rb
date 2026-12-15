# frozen_string_literal: true

require 'rails_helper'

# Catálogos › Firmas de correo: cómo se arma y cómo sale en los correos de una campaña.
RSpec.describe EmailSignatures::Campaign do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:signature) { sign('Ventas', 'person' => 'Ana <b>López</b>', 'phone' => '81 1234 5678', 'whatsapp' => '8112345678', 'website' => 'grupo.com') }

  def sign(name, data = {}) = account.email_signatures.create!(name: name, data: data)

  def picture = { io: Rails.root.join('spec/assets/sample.png').open, filename: 'logo.png', content_type: 'image/png' }

  def campaign(signature_id)
    account.tracking_campaigns.create!(name: 'Prueba', engine: '2', status: 'saved', user: admin, inbox: inbox, scheduled_for: Time.current,
                                       brief: TrackingCampaigns::Motor2Brief.brief('kind' => 'communicate', 'signature_id' => signature_id),
                                       touches: { 'attempts' => 1, 'emails' => [{ 'body' => 'x', 'files' => [] }] })
  end

  def mail_for(camp, attrs = { campaign_touch: true })
    contact = create(:contact, account: account, name: 'Mario López')
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    create(:contact_tracking, account: account, inbox: inbox, contact: contact, conversation: conversation, tracking_campaign: camp)
    text = "Cerramos el 25\n\n¿No quieres recibir más correos? [Darse de baja](https://app.ejemplo.com/baja/abc)"
    message = create(:message, account: account, conversation: conversation, inbox: inbox, message_type: 'outgoing', content: text,
                               content_attributes: attrs)
    mailer = ConversationReplyMailer.new
    allow(ConversationReplyMailer).to receive(:new).and_return(mailer)
    allow(mailer).to receive(:smtp_config_set_or_development?).and_return(true)
    ConversationReplyMailer.email_reply(message).message
  end

  def html_of(mail) = (mail.html_part || mail).body.decoded.force_encoding('UTF-8')

  it 'los datos se limpian y van escapados; los teléfonos y la página se pueden tocar' do
    html = EmailSignatures::Html.new(signature).render
    expect(html).to include('Ana &lt;b&gt;López', 'href="tel:8112345678"', 'href="https://wa.me/528112345678"', 'href="https://grupo.com"')
    expect(sign('Mala', 'website' => 'javascript:alert(1)').data).not_to have_key('website')
  end

  it 'la primera es la principal; al marcar otra o borrarla, siempre queda una' do
    other = sign('General')
    expect([signature, other].map { |s| s.reload.principal }).to contain_exactly(true, false)
    account.email_signatures.find_by(principal: false).update!(principal: true)
    expect(account.email_signatures.where(principal: true).count).to eq(1)
    account.email_signatures.find_by(principal: true).destroy!
    expect(account.email_signatures.sole).to be_principal
  end

  it 'va antes de «Darse de baja», con su imagen dentro del correo' do
    signature.image.attach(picture)
    mail = mail_for(campaign(signature.id))
    html = html_of(mail)
    expect(html.index('Cerramos el 25')).to be < html.index('data-firma')
    expect(html.index('data-firma')).to be < html.index('Darse de baja')
    expect(html).to include('cid:', 'alt="Ana')
    expect(mail.attachments.map(&:inline?)).to eq([true])
  end

  it 'el banner va en los correos de la campaña, no en las respuestas de su agente' do
    signature.banner.attach(picture)
    expect(EmailSignatures::Html.new(signature).render).to include('logo.png')
    reply = mail_for(campaign(signature.id), { ai_agent: true })
    expect(html_of(reply)).to include('data-firma')
    expect(reply.attachments).to be_empty
  end

  it 'sin firma, o una campaña de antes con la suya de texto' do
    expect(html_of(mail_for(campaign('none')))).not_to include('data-firma')
    template = create(:tracking_template, account: account, email_signature: 'Ana · Ventas')
    tracking = ->(camp) { ContactTracking.new(account: account, inbox: inbox, tracking_template: template, tracking_campaign: camp) }
    expect(ContactTrackings::Signature.apply('Hola', tracking.call(campaign(nil)))).to include('Ana · Ventas')
    expect(ContactTrackings::Signature.apply('Hola', tracking.call(campaign('none')))).not_to include('Ana · Ventas')
  end

  it 'al borrar una en uso, sus campañas pasan a la otra' do
    camp = campaign(signature.id)
    other = sign('General')
    expect(signature.campaigns).to eq([camp])
    described_class.replace!(signature, other)
    expect(camp.reload.brief['signature_id']).to eq(other.id)
  end
end
