require 'rails_helper'

RSpec.describe ContactTrackings::ServiceRequests::NamedUnit do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:case_type) { CaseType.create!(account: account, name: 'Renta Unidades', color: '#3b82f6') }
  let(:escalation) do
    '@solicitudes -> @crear_ticket(tipo=Renta Unidades) -> @agendar_calendar(horario=24h) -> ' \
      '{{hoja_buscar: Servicio Gruas | tipo~?; peso_max_t>=? | Calendar_ID, tipo, peso_max_t}}'
  end
  let(:ruta) { ContactTrackings::RouteMap::Route.new(name: 'solicitud_servicio', escalation: escalation) }
  let(:tracking) do
    create(:contact_tracking, account: account, inbox: inbox, conversation: conversation,
                              complementary_prompt: "@ruta(solicitud_servicio #solicita_servicio: pide un servicio): - -> #{escalation}")
  end
  let(:source) { create(:knowledge_source, account: account, source_type: 'google_sheet', name: 'Servicio Gruas') }
  let!(:caso) do
    CaseTicket.create!(account: account, conversation: conversation, contact: conversation.contact, case_type: case_type, title: 'x',
                       metadata: { 'servicio' => { 'label' => 'Flete contenedor frío', 'equipment_type' => 'contenedor',
                                                   'date' => '2027-11-28', 'time' => '20:00' }, 'estado' => 'apartado', 'meeting_id' => 3 })
  end

  before do
    [['TP-64', 'c64', 'Low boy', '60'], ['TP-14', 'c14', 'Plataforma plana', '25']].each_with_index do |(remolque, cal, tipo, peso), i|
      GoogleSheetRow.create!(account: account, knowledge_source: source, row_index: i,
                             data: { 'remolque' => remolque, 'Calendar_ID' => cal, 'tipo' => tipo, 'peso_max_t' => peso })
    end
  end

  def preguntar(texto, branch: ruta)
    mensaje = create(:message, account: account, inbox: inbox, conversation: conversation, content: texto)
    described_class.new(tracking: tracking, message: mensaje, timezone: 'America/Mexico_City', cases: [caso], branch: branch).call
  end

  it 'una unidad que no está en la hoja: lo dice (conv. 72: «¿El TP-05 no lo tienes disponible?»)' do
    expect(preguntar('El TP-05 no lo tienes disponible?')).to start_with('La TP-05 no la tengo en mi lista de unidades.')
  end

  it 'una unidad de la hoja: los horarios de esa unidad para el servicio' do
    plan = ContactTrackings::ServiceRequests::Scheduler::Plan.new(ticket: caso, offers: [], note: 'a las 20:00 no hay, ni más tarde ese día')
    allow_any_instance_of(ContactTrackings::ServiceRequests::Scheduler).to receive(:plan_unit) do |_agenda, ticket, numero, fila| # rubocop:disable RSpec/AnyInstance
      expect([ticket.id, numero, fila['remolque']]).to eq([caso.id, 1, 'TP-14'])
      plan
    end

    expect(preguntar('¿la tp 14 está libre?')).to include('Servicio 1').and include('las 20:00 no hay')
  end

  it 'no interviene si no pregunta por tenerla, ni con números que no son unidades' do
    expect(preguntar('qué placas tiene la TP-64', branch: nil)).to be_nil
    expect(preguntar('mejor a las 18 hrs, son 2 tons')).to be_nil
  end
end
