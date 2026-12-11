# frozen_string_literal: true

require 'rails_helper'

# Correos de un Agente IA (campañas): firman con el nombre del agente («Andrés de Marketing», no el usuario con que
# se guardan) y llevan sus archivos dentro (la imagen a la vista), con tope de 10 MB; lo que pase queda como liga.
RSpec.describe ConversationReplyMailer do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: agent) }
  let(:class_instance) { described_class.new }

  before do
    allow(described_class).to receive(:new).and_return(class_instance)
    allow(class_instance).to receive(:smtp_config_set_or_development?).and_return(true)
    inbox.update!(business_name: 'Marketing')
  end

  def message(attrs = {})
    create(:message, { account: account, conversation: conversation, message_type: 'outgoing', sender: agent,
                       content: 'Te invito al webinar' }.merge(attrs))
  end

  def with_flyer(msg)
    msg.attachments.create!(account: account, file_type: :image,
                            file: fixture_file_upload(Rails.root.join('spec/assets/sample.png'), 'image/png'))
    msg
  end

  it 'el remitente es el nombre del agente IA y el negocio' do
    mail = described_class.email_reply(message(content_attributes: { ai_agent: true, ai_agent_name: 'Andrés' })).deliver_now
    expect(mail[:from].display_names.first).to include('Andrés').and include('Marketing')
    expect(mail[:from].display_names.first).not_to include(agent.available_name)
  end

  it 'un agente IA sin nombre sale solo con el negocio' do
    mail = described_class.email_reply(message(content_attributes: { ai_agent: true })).deliver_now
    expect(mail[:from].display_names.first).to eq('Marketing')
  end

  it 'la imagen va dentro del correo (cid), sin «click here»' do
    mail = described_class.email_reply(with_flyer(message)).deliver_now
    expect(mail.attachments.size).to eq(1)
    expect(mail.attachments.first).to be_inline
    expect(mail.html_part.decoded).to include('cid:')
    expect(mail.html_part.decoded).not_to include('click here')
  end

  it 'la imagen a la vista no pasa de 480 px de ancho' do
    msg = with_flyer(message)
    msg.attachments.first.file.blob.update!(metadata: { 'width' => 1189, 'height' => 1323, 'analyzed' => true })
    html = described_class.email_reply(msg).deliver_now.html_part.decoded
    expect(html).to include('width="480"').and include('width: 480px; max-width: 100%')
  end

  it 'una imagen chica se queda en su tamaño' do
    msg = with_flyer(message)
    msg.attachments.first.file.blob.update!(metadata: { 'width' => 200, 'analyzed' => true })
    expect(described_class.email_reply(msg).deliver_now.html_part.decoded).to include('width="200"')
  end

  it 'fuera de un toque de campaña, una liga sola sigue como liga' do
    html = described_class.email_reply(message(content: '[Ver](https://x.com)')).deliver_now.body.decoded
    expect(html).not_to include('bgcolor=')
    expect(html).to include('<a href="https://x.com">Ver</a>')
  end

  it 'lo que pasa del tope queda como liga' do
    stub_const('ConversationReplyMailerAttachments::MAX_ATTACHMENTS_BYTES', 10)
    mail = described_class.email_reply(with_flyer(message)).deliver_now
    expect(mail.attachments).to be_empty
    expect(mail.decoded).to include('sample.png')
  end

  context 'when es un toque de campaña' do
    before do
      conversation.update!(additional_attributes: { 'mail_subject' => 'Webinar de diciembre' })
      message(content: 'Primer toque', content_attributes: { campaign_touch: true })
    end

    it 'llega como correo nuevo: sin «Re:», sin In-Reply-To y sin citar el anterior' do
      mail = described_class.email_reply(message(content: 'Segundo toque', content_attributes: { campaign_touch: true })).deliver_now
      expect(mail.subject).to eq('Webinar de diciembre')
      expect(mail.in_reply_to).to be_nil
      expect(mail.header['References']).to be_nil
      expect(mail.decoded).to include('Segundo toque')
      expect(mail.decoded).not_to include('Primer toque')
    end

    it 'el bloque «Botón» llega como botón; las ligas dentro de un texto siguen como liga' do
      content = "Regístrate aquí: [Registro](https://x.com/r)\n\n[REGISTRATE AQUÍ](https://x.com/r?a=1&b=2)"
      html = described_class.email_reply(message(content: content, content_attributes: { campaign_touch: true }))
                            .deliver_now.body.decoded
      expect(html).to include('bgcolor="#369eff"')
      expect(html).to match(%r{<a href="https://x.com/r\?a=1&amp;b=2"[^>]*background-color: #369eff[^>]*>REGISTRATE AQUÍ</a>})
      expect(html).to include('Regístrate aquí: <a href="https://x.com/r">Registro</a>')
    end

    it 'cuando el contacto contesta, la respuesta va en el hilo' do
      create(:message, account: account, conversation: conversation, message_type: 'incoming',
                       content: 'Me interesa', content_attributes: { email: { message_id: 'abc@cliente.com' } })
      mail = described_class.email_reply(message(content: 'Con gusto te cuento')).deliver_now
      expect(mail.subject).to eq('Re: Webinar de diciembre')
      expect(mail.in_reply_to).to eq('abc@cliente.com')
      expect(mail.decoded).to include('Me interesa')
    end
  end
end
