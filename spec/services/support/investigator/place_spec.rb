require 'rails_helper'

# docs/dali_investiga_en_la_platica_plan.md I6: no se culpa a una bandeja donde no se vio el problema. El modelo, simulado.
RSpec.describe Support::Investigator::Place do
  let(:company) { create(:account) }
  let(:user) { create(:user, account: company, role: :administrator) }
  let!(:front) { create(:inbox, account: company, name: 'Mostrador') }
  let!(:sales) { create(:inbox, account: company, name: 'Ventas') }
  let(:conversation) { create(:conversation, account: company, inbox: sales) }
  let!(:message) { create(:message, account: company, inbox: sales, conversation: conversation, content: 'Estamos cerrados') }
  let(:said) { 'los sábados les sale que estamos cerrados' }
  let(:investigation) do
    SupportInvestigation.start_from_chat!(SupportSession.open!(account: company, user: user, problem: said, source: 'portal'))
  end
  let(:asked) { [] }

  before { Support::Investigator::Database.setup! }

  def proof(table, id) = { 'hallazgo' => 'x', 'tabla' => table, 'id' => id }
  def lost?(*proofs, **result) = described_class.new(investigation).lost?(proofs, result.stringify_keys)

  def finding(inbox, *more)
    { causa: "Es #{inbox.name}.", veredicto: 'configuracion', seguridad: 'alta', que_hacer: 'Corrige.', descartado: [], siguiente: 'configuracion',
      evidencia: [proof('inboxes', inbox.id), *more], para_el_cliente: "Cambia el horario de #{inbox.name}." }
  end

  def reads(table) = [{ 'type' => 'function_call', 'call_id' => table, 'name' => 'read_rows', 'arguments' => { table: table }.to_json }]
  def says(result) = [{ 'type' => 'message', 'content' => [{ 'type' => 'output_text', 'text' => result.to_json }] }]

  def run(*replies)
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, config: { allowed_locales: %w[es], default_locale: 'es' })
    model = instance_double(Support::Investigator::Model)
    allow(model).to receive(:call) do |input:, **|
      asked << input.deep_dup
      Support::Investigator::Model::Reply.new(items: replies.shift, cost: 0.01)
    end
    Support::Investigator::Run.new(investigation, model: model).call
    investigation.reload
  end

  it 'si señala una que no nombró, tiene que haber visto ahí el problema' do
    expect(lost?(proof('inboxes', front.id))).to be(true)
    expect(lost?(proof('working_hours', front.working_hours.first.id), proof('messages', message.id))).to be(true)
    expect(lost?(proof('inboxes', sales.id), proof('messages', message.id))).to be(false)
    expect(lost?(proof('inboxes', sales.id), proof('conversations', conversation.id))).to be(false)
  end

  it 'con solo la revisión del canal, cuenta la que nombra la causa' do
    check = { 'hallazgo' => 'x', 'revision' => 'channel.web_widget.no_members' }
    expect(lost?(check, causa: 'Mostrador no tiene colaboradores.')).to be(true)
  end

  it 'no estorba si no señala una bandeja, si cita un error nuestro o si solo hay una' do
    expect(lost?(proof('automation_rules', 1), causa: 'La regla corre en Ventas.')).to be(false)
    expect(lost?(proof('inboxes', front.id), proof('support_internal_errors', 1))).to be(false)
    front.destroy!
    expect(lost?(proof('inboxes', sales.id))).to be(false)
  end

  ['en VENTAS sale cerrado', 'en la conversación 1 salió cerrado', 'mira …/conversations/1'].each do |text|
    context "when dijo «#{text}»" do
      let(:said) { text }

      it('ya dijo dónde') do
        expect(lost?(proof('inboxes', sales.id))).to be(false)
        expect(lost?(proof('inboxes', front.id))).to be(true)
        expect(described_class.new(investigation).hint).to be_nil
      end
    end
  end

  it 'al modelo se le dice que no dijo en cuál, y cuáles hay' do
    expect(Support::Investigator::Brief.new(investigation).case_text).to include('No dijo en cuál bandeja', '«Mostrador»', '«Ventas»')
  end

  context 'when pregunta alguien que no es Administrador' do
    let(:user) { create(:user, account: company, role: :agent) }

    it 'solo se nombran las suyas' do
      create(:inbox_member, inbox: sales, user: user)
      expect(described_class.new(investigation).hint).to match(/Tiene: «Ventas» \(\w+\)\.\z/)
    end
  end

  it 'se le pide una vez que lo busque, y corrige' do
    run(reads('inboxes'), says(finding(front)), reads('messages'), says(finding(sales, proof('messages', message.id))))
    expect(asked.third.last[:content]).to include('Búscalo en todas')
    expect(investigation).to have_attributes(verdict: 'configuracion', confidence: 'alta')
    expect(investigation.result['causa']).to eq('Es Ventas.')
  end

  it 'si insiste sin verlo, no se le dice al cliente' do
    run(reads('inboxes'), says(finding(front)), says(finding(front)))
    expect(investigation).to have_attributes(verdict: 'sin_confirmar', confidence: 'baja')
    expect(investigation.result['nota']).to include('que la persona no nombró')
    expect(asked.size).to eq(3)
  end
end
