require 'rails_helper'

# docs/soporte_eficiente_plan.md, «Test del canal».
RSpec.describe Support::ChannelTester do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator, email: 'pedro@example.com') }
  let(:telegram) do
    allow_any_instance_of(Channel::Telegram).to receive(:setup_telegram_webhook) # rubocop:disable RSpec/AnyInstance
    create(:channel_telegram, account: account).inbox
  end
  let(:email) { create(:channel_email, account: account).inbox }

  def prepare(inbox) = described_class.prepare(inbox: inbox, user: user)
  def tester(test) = described_class.new(ChannelTest.find(test.id))

  def incoming(inbox, content, conversation: create(:conversation, account: account, inbox: inbox), **attrs)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: content, **attrs)
  end

  it 'preparar no manda nada; correo escribe primero y los demás esperan a la persona' do
    expect { prepare(telegram) }.not_to change(Message, :count)
    expect(prepare(telegram)).to have_attributes(mode: 'receive_first', status: 'ready', code: match(/\ADALI-\d{4}\z/))
    expect(prepare(email).mode).to eq('send_first')
    email.channel.update!(email: user.email)
    expect(prepare(email.reload).mode).to eq('receive_first') # escribirse a sí mismo no prueba nada
    expect(described_class.kind(create(:channel_api, account: account).inbox)).to be_nil
  end

  it 'Telegram: entra la clave, contesta en esa conversación y termina cuando la acepta' do # rubocop:disable RSpec/MultipleExpectations
    test = prepare(telegram)
    incoming(telegram, "antes de empezar #{test.code}", created_at: 1.hour.ago)
    tester(test).start!
    other = incoming(telegram, 'un cliente cualquiera')
    expect(tester(test).advance!).to be(false)
    expect(test.reload).to have_attributes(receive_status: 'pending', outbound_message_id: nil)

    message = incoming(telegram, "hola #{test.code.downcase}")
    expect(tester(test).advance!).to be(false)
    reply = test.reload.outbound_message
    expect(test).to have_attributes(receive_status: 'received', inbound_message_id: message.id, send_status: 'sending')
    expect(reply).to have_attributes(conversation_id: message.conversation_id, message_type: 'outgoing', sender: user)
    expect(other.conversation.messages.outgoing).to be_empty

    reply.update!(source_id: '55')
    expect(tester(test).advance!).to be(true)
    expect(test.reload).to have_attributes(status: 'done', send_status: 'accepted')
    expect(tester(test).advance!).to be(false) # una sola vez
  end

  it 'si no salió dice por qué; WhatsApp espera el aviso de entrega antes de terminar' do
    whatsapp = create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox
    test = prepare(whatsapp)
    tester(test).start!
    incoming(whatsapp, test.code)
    tester(test).advance!
    test.reload.outbound_message.update!(source_id: 'wamid.1')
    expect(tester(test).advance!).to be(false)

    test.outbound_message.update!(status: :failed, external_error: '131026: Message undeliverable')
    expect(tester(test).advance!).to be(true)
    expect(test.reload).to have_attributes(send_status: 'failed', send_error: include('131026'))
  end

  it 'correo: solo escribe a la persona, cuenta como enviado cuando el servidor lo acepta y como recibido cuando contesta' do
    test = prepare(email)
    tester(test).start!
    message = test.reload.outbound_message
    expect(message.conversation.contact.email).to eq(user.email)
    message.update!(source_id: 'x@y') # se pone antes de mandarlo: no prueba nada
    tester(test).advance!
    expect(test.reload.send_status).to eq('sending')

    ChannelTest.email_accepted!(message)
    incoming(email, 'ok', conversation: message.conversation)
    expect(tester(test).advance!).to be(true)
    expect(test.reload).to have_attributes(send_status: 'accepted', receive_status: 'received')
  end

  it 'si no entra nada en 10 minutos lo dice, y no contesta una prueba que ya nadie espera' do
    test = prepare(telegram)
    tester(test).start!
    travel_to(11.minutes.from_now) { expect(tester(test).advance!).to be(true) }
    expect(test.reload).to have_attributes(receive_status: 'missed', send_status: 'skipped')

    late = prepare(telegram)
    tester(late).start!
    incoming(telegram, late.code)
    travel_to(3.hours.from_now) { tester(late).advance! }
    expect(late.reload).to have_attributes(receive_status: 'received', send_status: 'skipped', outbound_message_id: nil)
  end

  it 'no se empieza dos veces, una nueva cancela la anterior y hay tope por hora' do
    first = prepare(telegram)
    tester(first).start!
    expect { tester(first).start! }.to raise_error(described_class::Refused)
    tester(prepare(telegram)).start!
    expect(first.reload.status).to eq('cancelled')

    allow(PortalCommunity::Limiter).to receive(:exceeded?).and_return(true)
    expect { tester(prepare(telegram)).start! }.to raise_error(described_class::Refused)
  end
end
