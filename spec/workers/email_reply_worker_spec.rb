require 'rails_helper'

RSpec.describe EmailReplyWorker, type: :worker do
  let(:account) { create(:account) }
  let(:channel) { create(:channel_email, account: account) }
  let(:message) { create(:message, message_type: :outgoing, inbox: channel.inbox, account: account) }
  let(:private_message) { create(:message, private: true, message_type: :outgoing, inbox: channel.inbox, account: account) }
  let(:incoming_message) { create(:message, message_type: :incoming, inbox: channel.inbox, account: account) }
  let(:template_message) { create(:message, message_type: :template, content_type: :input_csat, inbox: channel.inbox, account: account) }
  let(:mailer) { double }
  let(:mailer_action) { double }

  describe '#perform' do
    context 'when emails are successfully sent' do
      before do
        allow(ConversationReplyMailer).to receive(:with).and_return(mailer)
        allow(mailer).to receive(:email_reply).and_return(mailer_action)
        allow(mailer_action).to receive(:deliver_now).and_return(true)
      end

      it 'calls mailer action with message' do
        described_class.new.perform(message.id)
        expect(mailer).to have_received(:email_reply).with(message)
        expect(mailer_action).to have_received(:deliver_now)
      end

      it 'does not call mailer action with a private message' do
        described_class.new.perform(private_message.id)
        expect(mailer).not_to have_received(:email_reply)
        expect(mailer_action).not_to have_received(:deliver_now)
      end

      it 'calls mailer action with a CSAT message' do
        described_class.new.perform(template_message.id)
        expect(mailer).to have_received(:email_reply).with(template_message)
        expect(mailer_action).to have_received(:deliver_now)
      end

      it 'does not call mailer action with an incoming message' do
        described_class.new.perform(incoming_message.id)
        expect(mailer).not_to have_received(:email_reply)
        expect(mailer_action).not_to have_received(:deliver_now)
      end
    end

    # C0 (docs/dali_terceros_y_correo_plan.md §3): sin SMTP_ADDRESS, como puede estar un servidor.
    context 'when the system has no outgoing mail' do
      before { message.conversation.contact.update!(email: 'cliente@ejemplo.com') }

      it 'sale por el SMTP de la bandeja o por su Google' do
        [{ smtp_enabled: true, smtp_address: 'smtp.empresa.com', smtp_port: 587 },
         { smtp_enabled: false, imap_enabled: true, provider: 'google', provider_config: { access_token: 't' } }].each do |config|
          channel.update!(config)
          sent = []
          allow_any_instance_of(Mail::Message).to receive(:deliver) { |mail| sent << mail.delivery_method.settings[:address] } # rubocop:disable RSpec/AnyInstance
          described_class.new.perform(message.id)
          expect(sent).to eq([config[:smtp_address] || 'smtp.gmail.com'])
          expect(message.reload.status).to eq('sent')
        end
      end

      it 'sin nada con qué enviar queda como fallido y con motivo' do
        described_class.new.perform(message.id)
        expect(message.reload).to have_attributes(status: 'failed', external_error: include('SMTP'))
      end

      it 'si el servidor rechaza la dirección, no queda como enviado' do
        channel.update!(smtp_enabled: true, smtp_address: 'smtp.empresa.com', smtp_port: 587)
        allow_any_instance_of(Mail::Message).to receive(:deliver).and_raise(Net::SMTPSyntaxError.new(nil, message: '501 bad address')) # rubocop:disable RSpec/AnyInstance
        described_class.new.perform(message.id)
        expect(message.reload).to have_attributes(status: 'failed', external_error: include('501'))
      end
    end

    context 'when emails are not sent' do
      before do
        allow(ConversationReplyMailer).to receive(:with).and_return(mailer)
        allow(mailer).to receive(:email_reply).and_return(mailer_action)
        allow(mailer_action).to receive(:deliver_now).and_raise(ArgumentError)
      end

      it 'mark message as failed' do
        expect { described_class.new.perform(message.id) }.to change { message.reload.status }.from('sent').to('failed')
      end
    end
  end
end
