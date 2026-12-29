require 'rails_helper'

# docs/agente_soporte_plan.md F2 (capa ②): explicar los permisos en palabras.
RSpec.describe Support::Checks::Permissions do
  let(:account) { create(:account) }
  let!(:boss) { create(:user, account: account, role: :administrator, name: 'Ana Jefa') }
  let(:seller) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account, name: 'WhatsApp Ventas') }

  def grant_for(user, role_key = nil)
    account_user = account.account_users.find_by(user: user)
    account_user.update!(access_role: AccessRole.for_account(account).find { |role| role.key == role_key }) if role_key
    Access::Grant.for(account_user.reload)
  end

  def check(user, role_key = nil, **) = described_class.new(account: account, user: user, grant: grant_for(user, role_key)).call(**)

  def finding(report, code) = report.findings.find { |item| item.code == code }

  it 'dice su rol y todas sus áreas con los nombres de la pantalla de Roles, sin marcarlo como falla' do
    report = check(seller, 'seller')

    expect(finding(report, 'permission.role.seller').title).to eq('Tu rol es «Vendedor»')
    summary = finding(report, 'permission.summary')
    expect(summary.detail).to include('Conversaciones: Solo lo suyo', 'Servicio: No entra', 'Tu rol no te deja:', 'Borrar')
    expect(report.status).to eq('ok')
  end

  it 'lo que pregunta sale como problema, con qué hacer y a qué Administrador pedírselo' do
    report = check(seller, 'seller', area: 'service', action: 'delete')

    expect(finding(report, 'permission.service.no_access')).to have_attributes(status: 'fail', where: include('Configuración › Roles'))
    expect(finding(report, 'permission.service.no_access').action).to include('Ana Jefa')
    expect(finding(report, 'permission.action.delete.denied').title).to eq('Tu rol no te deja: Borrar')
    expect(report.problem_codes).to eq(%w[permission.action.delete.denied permission.service.no_access])
  end

  it '«solo lo suyo» es el aviso de «no veo…», y «ve todo» es «no puedo cambiar»' do
    expect(finding(check(seller, 'seller', area: 'clients'), 'permission.clients.own_only'))
      .to have_attributes(status: 'warn', detail: include('Solo ves los clientes'))
    expect(finding(check(seller, 'supervisor', area: 'campaigns'), 'permission.campaigns.read_only').detail)
      .to include('ves todo, pero tu rol no te deja')
    expect(finding(check(seller, 'supervisor', area: 'clients'), 'permission.clients.all').status).to eq('ok')
  end

  it 'si no está en la bandeja, por eso no ve sus conversaciones; el Administrador ve todas' do
    report = check(seller, 'seller', inbox_id: inbox.id)
    expect(finding(report, 'permission.inbox.not_member')).to have_attributes(status: 'fail', title: 'No estás en la bandeja «WhatsApp Ventas»')

    create(:inbox_member, user: seller, inbox: inbox)
    expect(finding(check(seller, 'seller', inbox_id: inbox.id), 'permission.inbox.member').detail).to include('asignadas a ti')
    expect(finding(check(boss, inbox_id: inbox.id), 'permission.inbox.member')).to be_present
  end

  it 'no ve lo de sus compañeros: antes que el rol, si está en alguna bandeja de ese canal; no le nombra las que no ve' do
    whatsapp = create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox
    whatsapp.update!(name: 'WhatsApp Norte')
    report = check(seller, 'seller', area: 'conversations', kinds: ['WhatsApp'])
    expect(report.problem_codes).to eq(['permission.inbox.none_of_kind'])
    expect(finding(report, 'permission.inbox.none_of_kind').title).to eq('No estás en ninguna bandeja de WhatsApp')
    expect(report.to_h.to_s).not_to include('WhatsApp Norte')

    create(:inbox_member, user: seller, inbox: inbox)
    expect(check(seller, 'seller', kinds: ['WhatsApp']).problem_codes).to eq(['permission.inbox.none_of_kind'])
    expect(check(seller, 'seller', area: 'conversations', kinds: []).problem_codes).to eq(['permission.conversations.own_only'])
    create(:inbox_member, user: seller, inbox: whatsapp)
    expect(check(seller, 'seller', kinds: ['WhatsApp']).problem_codes).to eq([])
    expect(check(boss, kinds: ['WhatsApp']).problem_codes).to eq([])
  end

  it 'módulos apagados: para nadie aparece, y dice quién lo prende' do
    allow(Kontrolya::Modules).to receive(:new).and_wrap_original do |original, *args|
      original.call(*args).tap { |modules| allow(modules).to receive(:open?) { |key| key.to_s != 'workshop' } }
    end

    seller_report = check(seller, 'seller', module_key: 'workshop')
    expect(finding(seller_report, 'module.workshop.off').action).to eq('Solo un Administrador lo puede prender.')
    expect(finding(seller_report, 'permission.modules.off').detail).to include('Taller')
    expect(finding(check(boss, module_key: 'workshop'), 'module.workshop.off').action).to include('eres Administrador')
  end

  it 'el Administrador no tiene límites de rol' do
    report = check(boss, area: 'settings')
    expect(finding(report, 'permission.role.administrator')).to be_present
    expect(finding(report, 'permission.settings.all').status).to eq('ok')
    expect(finding(report, 'permission.summary')).to be_nil
  end

  it 'no acepta áreas, acciones ni módulos inventados' do
    expect { check(seller, area: 'magia') }.to raise_error(ArgumentError, /Área desconocida/)
    expect { check(seller, action: 'volar') }.to raise_error(ArgumentError, /Acción desconocida/)
    expect { check(seller, module_key: 'nada') }.to raise_error(ArgumentError, /Módulo desconocido/)
  end
end
