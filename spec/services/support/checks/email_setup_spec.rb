require 'rails_helper'

# C1 y C2 (docs/dali_terceros_y_correo_plan.md §3): conectar un correo y entender por qué no sale.
RSpec.describe Support::Checks::EmailSetup do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Rosa') }
  let(:check) { build_check(admin) }

  before do
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('AZURE_APP_ID', '').and_return('')
  end

  def build_check(user) = described_class.new(account: account, user: user, grant: Access::Grant.for(account.account_users.find_by(user: user)))
  def codes(report) = report.findings.map { |item| item.code.delete_prefix('email_setup.') }
  def mx(*hosts) = allow(Support::EmailProviders).to receive(:hosts).and_return(hosts)

  it 'Gmail: con el botón activado, el botón; si no, los datos y la contraseña de aplicación' do
    with_modified_env(GOOGLE_OAUTH_CLIENT_ID: 'x') { expect(codes(check.call(email: 'a@gmail.com'))).to eq(%w[provider button test]) }
    with_modified_env(GOOGLE_OAUTH_CLIENT_ID: nil) do
      report = check.call(email: 'mi correo es a@gmail.com')
      expect(codes(report)).to eq(%w[provider before data test])
      expect(report.findings.third.detail).to include('imap.gmail.com').and include('smtp.gmail.com')
    end
  end

  it 'dominio propio: reconoce a Google y a Microsoft por dónde llega su correo; al desconocido no le inventa servidores' do
    mx('aspmx.l.google.com')
    with_modified_env(GOOGLE_OAUTH_CLIENT_ID: 'x') { expect(codes(check.call(email: 'v@acme.com'))).to include('button') }
    mx('acme-com.mail.protection.outlook.com')
    expect(codes(check.call(email: 'v@acme.com'))).to eq(%w[provider microsoft_off test])
    mx('mail.acme.com')
    expect(codes(check.call(email: 'v@acme.com'))).to eq(%w[ask_host test])
    mx
    expect(codes(check.call(email: 'v@acme.com'))).to eq(%w[no_mail])
    allow(Support::EmailProviders).to receive(:hosts).and_return(nil)
    expect(codes(check.call(email: 'v@acme.com'))).to eq(%w[ask_host test])
  end

  it 'solo un Administrador: a los demás les dice a quién pedirlo' do
    admin
    expect { build_check(create(:user, account: account, role: :agent)).call(email: 'a@gmail.com') }.to raise_error(ArgumentError, /Rosa/)
    expect { check.call }.to raise_error(ArgumentError, /qué correo/)
  end

  it 'avisa si ese correo ya está conectado' do
    channel = create(:channel_email, account: account, email: 'ya@gmail.com')
    create(:inbox, account: account, channel: channel) unless channel.inbox
    expect(codes(check.call(email: 'ya@gmail.com')).first).to eq('exists')
  end

  describe Support::Checks::EmailConfig do
    def codes(**attrs)
      channel = Channel::Email.new({ email: 'v@acme.com', imap_enabled: true, imap_address: 'mail.acme.com', imap_port: 993, imap_enable_ssl: true,
                                     smtp_enabled: true, smtp_address: 'mail.acme.com', smtp_port: 587, smtp_login: 'v@acme.com' }.merge(attrs))
      described_class.new(channel).findings.map { |item| item.code.delete_prefix('channel.email.') }
    end

    it 'puerto y seguridad, SMTP apagado, Microsoft con contraseña' do
      expect(codes).to eq([])
      expect(codes(smtp_enable_ssl_tls: true, imap_enable_ssl: false)).to eq(%w[imap_port smtp_port])
      expect(codes(imap_address: 'outlook.office365.com')).to eq(%w[microsoft_password])
      expect(codes(smtp_address: 'smtp.office365.com', smtp_login: 'otro@acme.com')).to eq(%w[microsoft_smtp smtp_other_login])
      with_modified_env(SMTP_ADDRESS: nil) { expect(codes(smtp_enabled: false)).to eq(%w[no_smtp]) }
      with_modified_env(SMTP_ADDRESS: 'smtp.x.com') { expect(codes(smtp_enabled: false)).to eq(%w[system_smtp]) }
      expect(codes(provider: 'google', smtp_enabled: false)).to eq([])
    end
  end

  describe 'los errores de envío en palabras' do
    {
      '535-5.7.8 Username and Password not accepted' => 'credentials',
      '550 5.7.30 Basic authentication is not supported for Client Submission.' => 'microsoft_password',
      '550 5.4.5 Daily user sending limit exceeded' => 'limit',
      '553 5.7.1 Sender address rejected: not owned by user v@acme.com' => 'sender',
      '550 5.1.1 The email account that you tried to reach does not exist' => 'recipient',
      '452 4.2.2 The recipient mailbox is over quota' => 'mailbox_full',
      '550 5.7.26 Unauthenticated email is not accepted due to DMARC policy' => 'blocked',
      'getaddrinfo: Name or service not known' => 'server_not_found',
      'SSL_connect returned=1 errno=0 state=error: wrong version number' => 'encryption',
      'execution expired' => 'unreachable',
      'La bandeja no tiene con qué enviar correo: configura su SMTP.' => 'no_smtp'
    }.each do |error, slug|
      it(slug) { expect(Support::ErrorCatalog.translate(provider: 'email', error: error).code).to eq("message.email.#{slug}") }
    end

    it 'solo se reintenta lo pasajero' do
      expect(Support::ErrorCatalog.retryable?('message.email.unreachable')).to be(true)
      expect(Support::ErrorCatalog.retryable?('message.email.credentials')).to be(false)
    end
  end
end
