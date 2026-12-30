require 'rails_helper'

# docs/dali_investiga_en_la_platica_plan.md I2: investigar una plática sin caso, con los permisos de quien pregunta y sus propios topes.
RSpec.describe 'Investigar desde una plática' do # rubocop:disable RSpec/DescribeClass
  let(:kontrolya) { create(:account) }
  let(:company) { create(:account) }
  let(:admin) { create(:user, account: company, role: :administrator) }
  let(:seller) { create(:user, account: company, role: :agent) }
  let(:reached) { Support::Investigator::LimitReached }
  let(:portal) do
    create(:portal, account: kontrolya, slug: Assistant::GuidePublisher.portal_slug, config: { allowed_locales: %w[es], default_locale: 'es' })
  end

  before do
    portal
    Support::Investigator::Database.setup!
  end

  def session_of(user, account: company) = SupportSession.open!(account: account, user: user, problem: 'mi número no contesta', source: 'portal')
  def start(session) = SupportInvestigation.start_from_chat!(session)
  def toolbox(user) = Support::Investigator::Toolbox.new(start(session_of(user)))
  def ask(box, name, args = {}) = JSON.parse(box.call(name, args))

  describe 'permisos' do
    let(:inbox) { create(:inbox, account: company) }
    let!(:foreign) do
      create(:conversation, account: company, inbox: inbox, assignee: admin).tap do |talk|
        create(:message, account: company, conversation: talk, inbox: inbox, content: 'PLATICA-AJENA')
      end
    end

    it 'un Administrador lee los datos de su empresa, pero no gasta la IA del agente' do
      box = toolbox(admin)
      expect(ask(box, 'read_rows', 'table' => 'messages', 'columns' => ['content']).to_json).to include('PLATICA-AJENA')
      expect(ask(box, 'agent_repeat', 'conversation' => foreign.display_id)['error']).to include('no se puede usar')
      expect(box.definitions.pluck(:name)).to eq(Support::Investigator::Toolbox::TOOLS.keys - ['agent_repeat'])
    end

    it 'quien solo ve lo suyo no recibe nada de lo demás, por ninguna herramienta' do
      seller.account_users.first.update!(access_role: AccessRole.for_account(company).find { |role| role.key == 'seller' })
      box = toolbox(seller)
      box.reach # con sus permisos de ahora
      calls = Support::Investigator::Toolbox::TOOLS.keys.index_with { { 'conversation' => foreign.display_id } }
      calls.merge!('read_rows' => { 'table' => 'messages' }, 'count_rows' => { 'table' => 'messages' },
                   'agent_version_at' => { 'agent' => 1, 'at' => '2026-01-01' },
                   'search_code' => { 'query' => 'class Message' }, 'read_code' => { 'path' => 'app/models/label.rb' })
      answers = calls.map { |name, args| ask(box, name, args) }
      answers += Support::Investigator::DaliChecks::CHECKS.map do |name|
        ask(box, 'revisar', 'revision' => name, 'conversation' => foreign.display_id)
      end
      expect(answers.to_json).not_to include('PLATICA-AJENA')
      expect(box.rows_read).to be_empty
      expect(box.definitions.pluck(:name)).to match_array(Support::Investigator::Reach::OWN)
    end

    it 'si dejó la empresa o de rol a media plática, cuenta lo de ahora' do
      left = start(session_of(seller))
      demoted = start(session_of(admin))
      seller.account_users.destroy_all
      admin.account_users.first.update!(role: :agent)
      box = Support::Investigator::Toolbox.new(left)
      expect(box.definitions).to be_empty
      expect(ask(box, 'revisar', 'revision' => 'channel')['error']).to include('no se puede usar')
      expect(Support::Investigator::Toolbox.new(demoted).reach.tools).to eq(Support::Investigator::Reach::OWN)
    end

    it 'no la puede pedir quien no es de la empresa' do
      expect { start(session_of(create(:user, account: kontrolya))) }.to raise_error(Support::Investigator::Denied)
      expect { start(session_of(nil)) }.to raise_error(Support::Investigator::Denied)
    end
  end

  it 'le pasa lo que escribió esa persona, nunca las pláticas de los demás' do
    session = session_of(seller)
    [[seller, 'desde ayer', session], [admin, 'PLATICA-DEL-JEFE', nil]].each do |user, text, about|
      chat = PortalChat.create!(account: kontrolya, portal: portal, visitor_key: SecureRandom.hex, user: user)
      chat.messages.create!(role: 'user', content: text, support_account: company, support_session: about)
    end
    brief = Support::Investigator::Brief.new(start(session))
    expect(brief.case_text).to include('mi número no contesta', 'desde ayer')
    expect(brief.case_text).not_to include('PLATICA-DEL-JEFE')
    expect(brief.instructions).to include('NO es Administrador', 'no hay agent_repeat')
    expect(Support::Investigator::Brief.new(start(session_of(admin))).instructions).not_to include('NO es Administrador')
  end

  it 'concluye y guarda el resultado, sin caso, sin nota y sin avisarle a nadie' do
    label = create(:label, account: company, title: 'suya')
    result = { causa: 'La etiqueta está mal.', veredicto: 'conocimiento', seguridad: 'alta', que_hacer: 'Corrígela.',
               descartado: ['El canal'], siguiente: 'dato',
               evidencia: [{ hallazgo: 'Lo dice', tabla: 'labels', id: label.id }], para_el_cliente: 'Corrige la etiqueta.' }
    replies = [[{ 'type' => 'function_call', 'call_id' => 'a', 'name' => 'read_rows', 'arguments' => { table: 'labels' }.to_json }],
               [{ 'type' => 'message', 'content' => [{ 'type' => 'output_text', 'text' => result.to_json }] }]]
    model = instance_double(Support::Investigator::Model)
    allow(model).to receive(:call) { Support::Investigator::Model::Reply.new(items: replies.shift, cost: 0.01) }

    investigation = start(session_of(admin))
    expect { Support::Investigator::Run.new(investigation, model: model).call }.to not_change(CaseTicket, :count).and not_change(CaseEvent, :count)
    expect(investigation.reload).to have_attributes(status: 'finished', verdict: 'conocimiento', confidence: 'alta', case_ticket: nil)
    expect(investigation.result).to include('causa' => 'La etiqueta está mal.', 'descartado' => ['El canal'], 'nota' => include('Causa probable'))
  end

  describe 'topes' do
    def done(session, cost: 0.05) = start(session).tap { |each| each.add_cost!(cost) && each.finish! }

    it 'dos al día por persona; la misma revisión en curso no gasta otra' do
      session = session_of(admin)
      first = start(session)
      expect(start(session)).to eq(first)
      done(session_of(admin))
      expect { start(session_of(admin)) }.to raise_error(reached, /persona/)
      expect(start(session_of(seller))).to be_running
      travel_to(1.day.from_now) { expect(start(session_of(admin))).to be_running }
    end

    it 'la que se detuvo sin gastar no le cuenta' do
      2.times { start(session_of(admin)).stop!('ai_unavailable') }
      expect(start(session_of(admin))).to be_running
    end

    it 'cinco al día por empresa' do
      5.times { done(session_of(create(:user, account: company, role: :agent))) }
      expect { start(session_of(admin)) }.to raise_error(reached, /empresa/)
      other = create(:account)
      expect(start(session_of(create(:user, account: other), account: other))).to be_running
    end

    it 'US$3 al día entre todas las empresas, contando lo que pueden gastar las que están en curso; aparte de las de los casos' do
      stub_const('SupportInvestigation::CHAT_PER_COMPANY', 99)
      people = Array.new(7) { create(:user, account: company, role: :agent) }
      people.first(6).each { |person| start(session_of(person)) }
      expect { start(session_of(people.last)) }.to raise_error(reached, /gasto/)
      SupportInvestigation.from_chat.find_each { |each| each.add_cost!(0.05) && each.finish! }
      expect(start(session_of(people.last))).to be_running
      expect(SupportInvestigation.spent_today).to eq(0)
    end
  end
end
