require 'rails_helper'

# docs/soporte_eficiente_plan.md F5: la red general (errores de pantalla, fallas del sistema y cambios recientes).
RSpec.describe Support::Checks::General do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Ana Jefa') }
  let(:agent) { create(:user, account: account, role: :agent, name: 'Luis Vega') }
  let(:inbox) { create(:inbox, account: account, name: 'Ventas') }

  before do
    allow(Sidekiq::ProcessSet).to receive(:new).and_return([{ 'queues' => Support::Checks::System::QUEUES.keys }])
    allow(Sidekiq::Queue).to receive(:new).and_return(instance_double(Sidekiq::Queue, latency: 0, size: 0))
  end

  def check(user = admin, **)
    described_class.new(account: account, user: user, grant: Access::Grant.for(account.account_users.find_by(user: user))).call(**)
  end

  def audit(type, id, action, changes, **options)
    by, at = { by: admin, at: 1.hour.ago }.merge(options).values_at(:by, :at)
    Audited::Audit.create!(auditable_type: type, auditable_id: id, action: action, audited_changes: changes, associated_type: 'Account',
                           associated_id: account.id, user_id: by&.id, user_type: ('User' if by), created_at: at)
  end

  def changes(user = admin) = check(user).findings.select { |item| item.code.start_with?('changes.') }

  it 'sin nada reconoce que no lo revisa; con errores del servidor dice que es del sistema' do
    expect(check.findings.first).to have_attributes(code: 'general.nothing_found', status: 'ok', detail: include('no quiere decir que funcione bien'))

    SupportErrorEvent.create!(account: account, user: admin, http_method: 'POST', resource: 'routes', action: 'create', status: 500,
                              reason: 'server_error', message: 'x', fields: [], occurrences: 4, last_at: 1.hour.ago)
    expect(check.problem_codes).to eq(%w[screen.routes.create.server_error system.server_error.routes.create])
  end

  it 'los cambios que hizo una persona, como pistas y sin valores; los del sistema no' do
    audit('Inbox', inbox.id, 'update', { 'working_hours_enabled' => [false, true], 'greeting_message' => %w[viejo SECRETO] })
    audit('Inbox', inbox.id, 'update', { 'message_templates' => [[], []] })
    audit('Inbox', inbox.id, 'update', { 'timezone' => %w[a b] }, by: nil)
    audit('AutomationRule', 0, 'destroy', { 'name' => 'Bienvenida' }, at: 2.hours.ago)

    expect(changes.map(&:title)).to eq(['Se cambió la bandeja «Ventas» (el saludo, el horario)', 'Se borró la automatización «Bienvenida»'])
    expect(changes.first).to have_attributes(status: 'unknown', detail: include('lo hizo Ana Jefa'))
    expect(check.to_h.to_json).not_to include('SECRETO')
    expect(check.problem_codes).to be_empty
  end

  it 'un agente solo ve lo de sus bandejas y su acceso, sin quién lo hizo' do
    audit('Inbox', inbox.id, 'update', { 'name' => %w[a b] })
    audit('InboxMember', 1, 'destroy', { 'user_id' => agent.id, 'inbox_id' => inbox.id }, at: 2.hours.ago)
    audit('InboxMember', 2, 'destroy', { 'user_id' => admin.id, 'inbox_id' => inbox.id }, at: 3.hours.ago)

    expect(changes(agent).map(&:title)).to eq(['Se quitó de la bandeja «Ventas» a tu usuario'])
    expect(changes(agent).first.detail).not_to include('Ana')
  end

  it 'los guardados de un agente IA salen juntos; lo viejo no' do
    template = create(:tracking_template, account: account, name: 'Vendedor')
    TrackingTemplateVersion.where(tracking_template_id: template.id).delete_all
    { 1 => 1.hour.ago, 2 => 2.hours.ago, 3 => 20.days.ago }.each do |version, at|
      TrackingTemplateVersion.create!(account: account, tracking_template: template, version: version, source: 'manual', snapshot: { 'a' => 1 },
                                      created_at: at)
    end
    expect(changes.map(&:title)).to eq(['Se guardaron cambios en el agente IA «Vendedor» (2 veces)'])
  end

  it 'los de la ficha 2.0 también; un guardado que deja fila en las dos tablas cuenta una vez' do
    form = ->(data) { Motor2::AgentForm.new(account, data, user: admin, template: account.tracking_templates.find_by(name: 'Lía')).save }
    travel_to(3.hours.ago) { form.call('name' => 'Lía', 'objective' => 'Atender', 'motor2' => { 'instructions' => 'uno' }) }
    expect(changes.map(&:title)).to eq(['Se guardaron cambios en el agente IA «Lía»'])
    travel_to(1.hour.ago) { form.call('motor2' => { 'instructions' => 'SECRETO' }) }
    expect(changes.map(&:title)).to eq(['Se guardaron cambios en el agente IA «Lía» (2 veces)'])
    expect(check.to_h.to_json).not_to include('SECRETO')
  end
end
