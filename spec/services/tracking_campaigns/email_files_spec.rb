# frozen_string_literal: true

require 'rails_helper'

# Campaña por correo (Comunicar, Invitar y Ofrecer): insertar una imagen (se ve al abrirlo, donde se puso) y adjuntar un
# archivo (solo adjunto), como en Gmail.
RSpec.describe TrackingCampaigns::EmailFiles do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:contact) { create(:contact, account: account, name: 'Mario López', email: 'mario@ejemplo.com') }

  def campaign(emails, kind: 'communicate')
    account.tracking_campaigns.create!(name: 'Prueba', engine: '2', status: 'saved', user: admin, inbox: inbox, scheduled_for: Time.current,
                                       brief: { 'kind' => kind },
                                       touches: TrackingCampaigns::Motor2Brief.touches('attempts' => emails.size, 'emails' => emails))
  end

  def file(camp, name, rules = { 'email' => true })
    camp.files.new(account: account, name: name, rules: rules).tap do |f|
      f.file.attach(io: Rails.root.join('spec/assets/sample.png').open, filename: "#{name}.png", content_type: 'image/png')
      f.save!
    end
  end

  def write(camp, emails)
    camp.update!(touches: TrackingCampaigns::Motor2Brief.touches('attempts' => emails.size, 'emails' => emails))
  end

  def mail_for(camp, number = 1)
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    tracking = create(:contact_tracking, account: account, inbox: inbox, contact: contact, conversation: conversation, tracking_campaign: camp,
                                         attempt_count: number - 1, tracking_template: create(:tracking_template, account: account))
    message = Messages::MessageBuilder.new(admin, conversation, { content: Motor2::CampaignTouch.email_text(camp, tracking), campaign_touch: true,
                                                                  attachments: ContactTrackings::AttemptFiles.signed_ids_for(tracking, number) })
                                      .perform
    email_of(message)
  end

  def email_of(message)
    mailer = ConversationReplyMailer.new
    allow(ConversationReplyMailer).to receive(:new).and_return(mailer)
    allow(mailer).to receive(:smtp_config_set_or_development?).and_return(true)
    Mail.new(ConversationReplyMailer.email_reply(message).message.to_s)
  end

  it 'la insertada se ve donde se puso y la adjunta llega solo como adjunto, como en Gmail' do
    camp = campaign([{ 'body' => 'x', 'files' => [] }])
    photo = file(camp, 'foto')
    flyer = file(camp, 'flyer')
    write(camp, [{ 'body' => "Hola {{contacto}}\n\n[![Foto](archivo:#{photo.id}/240)](https://ejemplo.com/promo)\n\nAdiós", 'files' => [flyer.id] }])
    mail = with_modified_env(FRONTEND_URL: 'https://app.ejemplo.com') { mail_for(camp) }

    tree = ->(x) { x.multipart? ? [x.mime_type, x.parts.map(&tree)] : x.mime_type }
    expect(tree.call(mail)).to eq(['multipart/mixed', [['multipart/related', ['text/html', 'image/png']], 'image/png']])
    expect(mail.parts.last.content_disposition).to start_with('attachment')
    html = mail.parts.first.parts.first.decoded
    cid = mail.parts.first.parts.last.cid
    expect(html).to match(/Hola Mario.*cid:#{Regexp.escape(cid)}.*Adiós/m)
    expect(html).to include('width="240"', 'alt="Foto"', 'href="https://app.ejemplo.com/c/')
    expect(html.scan('<img').size).to eq(1)
  end

  it 'el preencabezado va oculto al principio, con los datos del contacto; sin él, nada' do
    camp = campaign([{ 'body' => 'Cerramos el 25', 'files' => [] }])
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    tracking = create(:contact_tracking, account: account, inbox: inbox, contact: contact, conversation: conversation, tracking_campaign: camp)
    message = create(:message, account: account, conversation: conversation, inbox: inbox, message_type: 'outgoing', content: 'Cerramos el 25',
                               content_attributes: { campaign_touch: true })
    expect(tracking.reload.tracking_campaign).to eq(camp)
    expect(email_of(message).to_s).not_to include('max-height:0')

    camp.update!(brief: TrackingCampaigns::Motor2Brief.brief('kind' => 'communicate', 'preheader' => ' Nos vemos en el 2027, {{contacto}} '))
    html = email_of(message).body.decoded
    expect(html.index('Nos vemos en el 2027, Mario')).to be < html.index('Cerramos el 25')
    expect(html).to include('display:none')
  end

  it '«Enviarme una prueba» llega igual' do
    camp = campaign([{ 'body' => 'x', 'files' => [] }])
    photo = file(camp, 'foto')
    flyer = file(camp, 'flyer')
    body = described_class.expand("Hola\n\n![Foto](archivo:#{photo.id}/480)", camp)
    mail = Motor2CampaignMailer.test_touch(to: 'a@b.com', subject: 'S', body: body,
                                           files: { ids: [flyer.file.blob.signed_id], visible: false }).message
    expect(mail.attachments.map(&:inline?)).to eq([true, false])
    expect(mail.to_s).to include('src=3D"cid:').or include('src="cid:')
  end

  it 'cada correo lleva los suyos; una repetición vacía de Comunicar, los del primero' do
    camp = campaign([{ 'body' => 'Uno', 'files' => [] }, { 'body' => 'Dos', 'files' => [] }, { 'body' => '', 'files' => [] }])
    one = file(camp, 'uno')
    two = file(camp, 'dos')
    write(camp, [{ 'body' => 'Uno', 'files' => [one.id] }, { 'body' => 'Dos', 'files' => [two.id] }, { 'body' => '', 'files' => [] }])
    tracking = ContactTracking.new(tracking_campaign: camp, inbox: inbox, tracking_template: TrackingTemplate.new)
    expect((1..3).map { |n| ContactTrackings::AttemptFiles.names_for(tracking, n) }).to eq([['uno'], ['dos'], ['uno']])
  end

  it 'con solo una imagen: la IA escribe el texto debajo o arriba, o va sola' do
    camp = campaign([{ 'body' => 'x', 'files' => [] }])
    ref = "![Foto](archivo:#{file(camp, 'foto').id}/480)"
    write(camp, [{ 'body' => ref, 'files' => [], 'image_text' => 'below' }])
    expect(TrackingCampaigns::Motor2Brief.email_body(camp, 1)).to be_nil
    expect(described_class.around(camp, 1, 'Texto de la IA')).to eq("#{ref}\n\nTexto de la IA")

    write(camp, [{ 'body' => ref, 'files' => [], 'image_text' => 'none' }])
    expect(TrackingCampaigns::Motor2Brief.email_body(camp, 1)).to eq(ref)
  end

  it 'los otros tipos y las campañas de antes siguen igual' do
    expect(described_class.on?(campaign([{ 'body' => 'x', 'files' => [] }], kind: 'reactivate'))).to be(false)
    # Recordar y Encuesta, desde 2026-12-15, como los demás
    expect(described_class.on?(campaign([{ 'body' => 'x', 'files' => [] }], kind: 'renew'))).to be(true)
    expect(described_class.on?(campaign([{ 'body' => 'x', 'files' => [] }], kind: 'survey'))).to be(true)
    old = campaign([{ 'body' => 'x' }])
    file(old, 'flyer', { 'first' => true })
    expect(described_class.on?(old)).to be(false)
    expect(ContactTrackings::AttemptFiles.names_for(
             ContactTracking.new(tracking_campaign: old, inbox: inbox, tracking_template: TrackingTemplate.new), 1
           ))
      .to eq(['flyer'])
  end

  it 'no toma archivos de otra campaña ni los ofrece en la plática' do
    camp = campaign([{ 'body' => 'x', 'files' => [] }])
    other = campaign([{ 'body' => 'x', 'files' => [] }])
    foreign = file(other, 'ajena')
    expect(described_class.expand("Hola ![X](archivo:#{foreign.id}/480)", camp)).to eq('Hola')
    file(camp, 'solo-correo')
    expect(Motor2::Config.new(create(:tracking_template, account: account), campaign: camp).attachments).to be_empty
  end

  it 'al duplicar apunta a los archivos de la copia' do
    camp = campaign([{ 'body' => '![X](archivo:5/480)', 'files' => [7], 'blocks' => [{ 'type' => 'image', 'file' => 5 }] }])
    TrackingCampaigns::EmailDraft.remap!(camp, { 5 => 50, 7 => 70 })
    expect(camp.reload.touches['emails'].first).to include('body' => '![X](archivo:50/480)', 'files' => [70])
    expect(camp.touches['emails'].first['blocks'].first['file']).to eq(50)
  end
end
