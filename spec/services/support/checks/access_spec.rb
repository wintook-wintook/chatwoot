require 'rails_helper'

# docs/agente_soporte_plan.md F17: «mi compañero no recibió la invitación», «no me llegan los avisos».
RSpec.describe Support::Checks::Access do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent, name: 'Ana López', email: 'ana@acme.test') }

  def grant_of(user) = Access::Grant.for(account.account_users.find_by(user: user))
  def check(user = admin) = described_class.new(account: account, user: user, grant: grant_of(user))
  def codes(report) = report.findings.map(&:code)

  before { allow(Support::Checks::System).to receive(:mail_down?).and_return(false) }

  it 'tus avisos: los de correo apagados con las palabras de la pantalla y push sin navegador que lo permita' do
    setting = agent.notification_settings.find_by(account_id: account.id)
    setting.update!(selected_email_flags: [:email_conversation_mention], selected_push_flags: [:push_conversation_assignment])

    report = check(agent).call
    expect(codes(report)).to eq(%w[access.notifications.email_off access.notifications.no_device])
    expect(report.findings.first.detail).to include('«Una conversación ha sido asignada a ti»')

    agent.notification_subscriptions.create!(subscription_type: :browser_push,
                                             subscription_attributes: { endpoint: 'https://push.test/1', p256dh: 'x', auth: 'y' },
                                             identifier: 'https://push.test/1')
    expect(codes(check(agent).call)).to include('access.notifications.push_ok')
  end

  it 'un compañero: invitación sin aceptar, nunca entró, puede entrar' do
    agent.update_columns(confirmed_at: nil, confirmation_sent_at: 2.days.ago) # rubocop:disable Rails/SkipsModelValidations
    expect(check.call(person: 'ana@acme').findings.last).to have_attributes(code: 'access.person.invitation_pending', where: 'Ajustes › Agentes')

    agent.update_columns(confirmed_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    expect(codes(check.call(person: 'López'))).to eq(['access.person.never_signed_in'])

    agent.update_columns(last_sign_in_at: 1.hour.ago) # rubocop:disable Rails/SkipsModelValidations
    expect(check.call(person: 'ana').findings.last.detail).to start_with('Su rol: ')
  end

  it 'cuenta suspendida y correos del sistema caídos; un Agente no revisa a otros; quien no está en la cuenta' do
    account.update!(status: :suspended)
    allow(Support::Checks::System).to receive(:mail_down?).and_return(true)
    expect(codes(check.call)).to include('access.account_suspended', 'access.mail_down')

    expect { check(agent).call(person: 'admin') }.to raise_error(ArgumentError, /Administrador/)
    expect { check.call(person: 'nadie@x.test') }.to raise_error(ArgumentError, /No encontré/)
  end
end
