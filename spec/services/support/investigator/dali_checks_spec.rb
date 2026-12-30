require 'rails_helper'

# docs/dali_investiga_en_la_platica_plan.md I1: el investigador usa las revisiones de Dali, con la consulta en vivo a Meta.
RSpec.describe Support::Investigator::DaliChecks do
  let(:kontrolya) { create(:account) }
  let(:company) { create(:account) }
  let!(:admin) { create(:user, account: company, role: :administrator) }
  let(:seller) { create(:user, account: company, role: :agent) }
  let(:asker) { admin }
  let(:ticket) { CaseTicket.create!(account: kontrolya, title: 'No llegan', contact: create(:contact, account: kontrolya)) }
  let(:toolbox) { Support::Investigator::Toolbox.new(SupportInvestigation.start!(case_ticket: ticket)) }
  let(:inbox) do
    channel = create(:channel_whatsapp, account: company, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
    channel.update_columns(provider_config: { 'api_key' => 'tok-secreto', 'phone_number_id' => 'ph1', 'business_account_id' => 'waba1' }) # rubocop:disable Rails/SkipsModelValidations
    channel.inbox.tap { |found| found.update!(name: 'WhatsApp Ventas') }
  end

  around do |example|
    Faker::Config.locale = :en
    I18n.with_locale(:es) { example.run }
  ensure
    Faker::Config.locale = nil
  end

  before do
    create(:portal, account: kontrolya, slug: Assistant::GuidePublisher.portal_slug, config: { allowed_locales: %w[es], default_locale: 'es' })
    Support::Investigator::Database.setup!
    allow(Sidekiq::ProcessSet).to receive(:new).and_return([{ 'queues' => %w[high low] }])
    allow(GlobalConfigService).to receive(:load).and_call_original
    allow(GlobalConfigService).to receive(:load).with('WHATSAPP_EMBEDDED_FACEBOOK_API_VERSION', 'v22.0').and_return('v22.0')
    SupportSession.open!(account: company, user: asker, problem: 'mi número no recibe').update!(case_ticket: ticket)
    inbox
  end

  def meta(status, body)
    stub_request(:get, /graph\.facebook\.com/).to_return(status: status, body: body.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  def check(revision, **args) = JSON.parse(toolbox.call('revisar', { revision: revision }.merge(args)))

  def proof(**given)
    { 'hallazgo' => 'Meta ya no reconoce el permiso', 'tabla' => nil, 'id' => nil, 'archivo' => nil, 'linea' => nil }.merge(given.stringify_keys)
  end

  def note(verdict, *proofs)
    Support::Investigator::Note.new({ 'veredicto' => verdict, 'seguridad' => 'alta', 'causa' => 'x', 'que_hacer' => 'Reconéctalo',
                                      'siguiente' => 'configuracion', 'evidencia' => proofs }, toolbox)
  end

  it 'le pregunta en vivo a Meta y con eso comprueba la causa' do
    meta(401, { error: { code: 190 } })
    result = check('channel', inbox: 'WhatsApp Ventas')
    expect(result['con_permisos_de']).to eq('quien reportó')
    expect(result['findings']).to include(hash_including('code' => 'channel.whatsapp.token', 'status' => 'fail'))
    expect(result.to_json).not_to include('tok-secreto')

    found = note('configuracion', proof(revision: 'channel.whatsapp.token'))
    expect(found).to have_attributes(verdict: 'configuracion', confidence: 'alta')
    expect(found.to_s).to include('(revisión channel.whatsapp.token)')
  end

  it 'lo que no se revisó no es prueba, ni cuela una tabla que no se leyó, ni alcanza para culpar al código' do
    meta(401, { error: { code: 190 } })
    expect(note('configuracion', proof(revision: 'channel.whatsapp.token'))).to have_attributes(verdict: 'sin_confirmar', confidence: 'baja')

    check('channel', inbox: 'WhatsApp Ventas')
    mixed = note('codigo', proof(revision: 'channel.whatsapp.token', tabla: 'inboxes', id: 999, archivo: 'app/inventado.rb', linea: 3))
    expect(mixed.verdict).to eq('sin_confirmar')
    expect(mixed.to_s).not_to match(/999|inventado/)
  end

  it 'si Meta no contesta, no se puede citar ni como bien ni como mal' do
    stub_request(:get, /graph\.facebook\.com/).to_timeout
    codes = check('channel', inbox: 'WhatsApp Ventas')['findings'].select { |finding| finding['status'] == 'unknown' }.pluck('code')
    expect(codes).to include('channel.whatsapp.token')
    expect(toolbox.codes_read.to_a & codes).to be_empty
  end

  it 'un vistazo de todas las bandejas no es prueba' do
    expect(check('channel')['findings'].pluck('code')).to include('channel.whatsapp.overview')
    expect(toolbox.codes_read).to be_empty
  end

  it 'no guarda nada: ni revisión, ni caso, ni cambios' do
    meta(401, { error: { code: 190 } })
    toolbox
    expect { described_class::CHECKS.each { |name| check(name) } }
      .to not_change(SupportSession, :count).and not_change(CaseTicket, :count).and(not_change { SupportSession.last.reload.findings })
    expect(toolbox.instance_variable_get(:@investigation).steps.pluck(:status).uniq).to eq(['ok'])
    expect(check('borrar_todo')['error']).to include('no existe')
  end

  context 'when cuando reportó alguien que no ve esa bandeja' do
    let(:asker) { seller }

    it 'se revisa con sus permisos' do
      result = check('channel', inbox: 'WhatsApp Ventas')
      expect(result).to include('con_permisos_de' => 'quien reportó', 'error' => /No encontré la bandeja/)
      expect(check('automation')['error']).to include('solo las ve el Administrador')
      expect(toolbox.codes_read).to be_empty
    end

    it 'corre todas, sin dejar creados los roles ni los ajustes que la empresa no tenía' do
      meta(401, { error: { code: 190 } })
      toolbox
      modules = Assistant::SupportMoreChecks::SUPPORT_MODULE_RULES.keys
      expect do
        (described_class::CHECKS - ['module_rules']).each { |name| check(name) }
        modules.each { |name| check('module_rules', rules_module: name) }
      end.to not_change(AccessRole, :count).and not_change(CaseSetting, :count).and not_change(InstallationConfig, :count)
      expect(SupportInvestigation.last.steps.pluck(:status).uniq - ['denied']).to eq(['ok'])
    end

    it 'si ya no está en la empresa, con los del Administrador' do
      toolbox
      seller.account_users.destroy_all
      expect(check('channel')).to include('con_permisos_de' => 'el Administrador', 'findings' => be_present)
    end
  end
end
