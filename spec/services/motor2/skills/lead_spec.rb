# frozen_string_literal: true

require 'rails_helper'

# Campaña «Conseguir prospectos» (antes Generar citas, 2026-12-17): al que le interesa le hace sus preguntas, lo pasa con sus
# respuestas y deja la oportunidad. OpenAI no se llama: se simulan las respuestas del modelo (Motor2::Runner#complete).
RSpec.describe Motor2::Skills::Lead do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'John') }
  let(:seller) { create(:user, account: account, role: :agent, name: 'Víctor Ventas') }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Mario Pérez') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, assignee: nil) }
  let(:sales) { account.case_types.create!(name: 'Venta ZZ', case_class: :commercial) }
  let(:lead) { { 'ask' => true, 'questions' => ['Qué necesitas', '¿Para cuándo?'], 'opportunity' => true, 'case_type_id' => sales.id } }
  let(:brief) { { 'kind' => 'appointments', 'offer_goal' => 'relay', 'relay' => 'person', 'relay_user_id' => seller.id, 'lead' => lead } }
  let(:campaign) do
    account.tracking_campaigns.create!(name: 'Clima', engine: '2', status: 'saved', user: admin, inbox: inbox, scheduled_for: Time.current,
                                       brief: TrackingCampaigns::Motor2Brief.brief({ 'offer_what' => 'Aire acondicionado' }.merge(brief)))
  end
  let!(:tracking) do
    template = TrackingCampaigns::CampaignAgent.new(campaign, admin).save!(nil)
    attributes = Motor2::InboxRouter.attributes(template.reload, conversation).merge(tracking_campaign: campaign)
    ContactTracking.create!(attributes)
  end

  def tool_call(name, args = {})
    { 'role' => 'assistant', 'content' => nil,
      'tool_calls' => [{ 'id' => "call_#{name}", 'type' => 'function', 'function' => { 'name' => name, 'arguments' => args.to_json } }] }
  end

  def answer(text) = { 'role' => 'assistant', 'content' => text }

  def stub_model(*replies)
    allow_any_instance_of(Motor2::Runner).to receive(:complete).and_return(*replies) # rubocop:disable RSpec/AnyInstance
  end

  def extracted(found)
    allow_any_instance_of(Motor2::AnswerExtractor).to receive(:call).and_return(found) # rubocop:disable RSpec/AnyInstance
  end

  def says(text, *model)
    stub_model(*model)
    message = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: text, sender: contact)
    Motor2::ReplyJob.perform_now(message.id)
    extracted({})
    conversation.messages.outgoing.where(private: false).order(:id).last&.content.to_s
  end

  def interested! = says('me interesa', tool_call('le_interesa', resumen: 'Quiere clima'), answer('¡Con gusto! ¿Qué necesitas?'))

  def opportunities = account.case_tickets.where(contact: contact)

  before do
    create(:integrations_hook, account: account, app_id: 'openai', status: 'enabled', settings: { 'api_key' => 'sk-test' })
    allow_any_instance_of(Motor2::AnswerCheck).to receive_messages(answers?: true, about_business?: true) # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Motor2::AutoReplyCheck).to receive(:auto?).and_return(false) # rubocop:disable RSpec/AnyInstance
    extracted({})
    allow(TrackingCampaigns::ProspectClassifier).to receive(:call)
  end

  it 'limpia las preguntas: con sus signos, sin repetir y hasta 4' do
    expect(TrackingCampaigns::LeadOptions.questions(['Zona', 'zona', '¿Qué?', 'Hola, ¿para cuándo?', '', 'a', 'b', 'c']))
      .to eq(['¿Zona?', '¿Qué?', 'Hola, ¿para cuándo?', '¿a?'])
  end

  it 'le interesa → le pregunta en orden, no lo pasa todavía y ya cuenta como interesado' do
    expect(interested!).to end_with('¿Qué necesitas?')
    expect(tracking.reload).to have_attributes(prospect_stage: 'interested', outcome: nil)
    expect(tracking.motor2_state['lead']).to eq('asking')
    expect(opportunities).to be_empty

    extracted(1 => 'un minisplit')
    expect(says('un minisplit', answer('Perfecto. ¿Para cuándo?'))).to end_with('¿Para cuándo?')
    expect(conversation.reload.assignee).to be_nil
  end

  it 'con la última respuesta lo pasa (aunque la IA no use la herramienta) y crea la oportunidad con lo que dijo' do # rubocop:disable RSpec/MultipleExpectations
    interested!
    extracted(1 => 'un minisplit', 2 => 'el próximo mes')
    reply = says('un minisplit, el próximo mes', answer('¡Qué bien! ¿Algo más?'))
    expect(reply).to include('en un momento').and(satisfy { |text| text.exclude?('¿') })
    expect(conversation.reload.assignee).to eq(seller)
    expect(tracking.reload).to have_attributes(outcome: 'relayed: person', status: 'paused')

    ticket = opportunities.sole
    expect(ticket).to have_attributes(case_type: sales, assignee: seller, conversation: conversation)
    expect(ticket.description).to include('Campaña: Clima', '¿Qué necesitas? un minisplit', '¿Para cuándo? el próximo mes')
    expect(ticket.description.scan('un minisplit').size).to eq(1)
    expect(contact.reload.additional_attributes.dig('calificacion', 'respuestas')).to include('¿Qué necesitas?' => 'un minisplit')
    results = TrackingCampaigns::Motor2Results.new(campaign).call
    expect(results[:funnel]).to include(interested: 1, leads: 1, opportunities: 1)
  end

  it 'si ya lo había dicho todo, no le pregunta nada' do
    extracted(1 => 'un minisplit', 2 => 'mañana')
    interested!
    expect(conversation.reload.assignee).to eq(seller)
  end

  it 'si el contacto ya tiene una oportunidad abierta, usa esa' do
    existing = CaseTicket.create!(account: account, contact: contact, case_type: sales, title: 'La de antes', origin: :manual)
    extracted(1 => 'x', 2 => 'y')
    interested!
    expect(opportunities.sole).to eq(existing)
    expect(existing.reload.conversation).to eq(conversation)
    expect(conversation.messages.where(private: true).pluck(:content).join).to include('ya la tenía abierta')
  end

  it 'una pregunta que no contesta se hace dos veces y se sigue sin ella' do
    interested!
    says('mmm', answer('Cuéntame. ¿Qué necesitas?'))
    expect(says('no sé', answer('No te preocupes. ¿Para cuándo?'))).to end_with('¿Para cuándo?')
    expect(tracking.reload.motor2_state['answers']).to eq('¿Qué necesitas?' => 'no contestó')
  end

  it '«el próximo mes» contesta la pregunta: no es «escríbeme más adelante»' do
    interested!
    runner = Motor2::Runner.new(Motor2::Config.for(tracking.reload), state: Motor2::State.new(tracking.motor2_state), conversation: conversation,
                                                                     tracking: tracking)
    runner.instance_variable_set(:@skills, Motor2::Skills.for(runner))
    names = runner.send(:tool_definitions).map { |t| t.dig(:function, :name) }
    expect(names).to include('guardar_respuesta', 'no_contactar', 'pasar_a_humano')
    expect(names).not_to include('mas_adelante', 'le_interesa')
  end

  it 'deja de contestar: a las 3 horas lo pasa con lo que alcanzó a decir; antes, no' do
    interested!
    extracted(1 => 'un minisplit')
    says('un minisplit', answer('Va. ¿Para cuándo?'))
    TrackingCampaigns::QuietLeads.call(1.hour.from_now)
    expect(conversation.reload.assignee).to be_nil

    TrackingCampaigns::QuietLeads.call(4.hours.from_now)
    expect(conversation.reload.assignee).to eq(seller)
    expect(opportunities.sole.description).to include('dejó de contestar', 'un minisplit')
    expect { TrackingCampaigns::QuietLeads.call(5.hours.from_now) }.not_to(change(opportunities, :count))
  end

  it 'lo dice claro: empiezan las preguntas aunque la IA no use la herramienta; «no me interesa» o «después», no' do
    expect(says('No me interesa', answer('Entiendo.'))).not_to include('¿Qué necesitas?')
    expect(says('me interesa pero después', answer('Va.'))).not_to include('¿Qué necesitas?')
    expect(says('Sí me interesa', answer('¡Perfecto! ¿Qué día te queda?'))).to end_with('¿Qué necesitas?')
    expect(tracking.reload.motor2_state['lead']).to eq('asking')
  end

  it 'una duda suya no gasta la pregunta; lo que dijimos nosotros no cuenta como su respuesta' do
    interested!
    2.times { says('¿dan garantía?', answer('Sí, por escrito. ¿Qué necesitas?')) }
    expect(tracking.reload.motor2_state['answers'].to_h).to be_empty

    seen = nil
    allow_any_instance_of(Motor2::AnswerExtractor).to receive(:call) { |_, args| (seen = args[:history]) && {} } # rubocop:disable RSpec/AnyInstance
    says('uno para la sala', answer('Va. ¿Qué necesitas?'))
    expect(seen.reject { |m| m[:role].to_s == 'user' }.pluck(:content)).to eq(['¿Qué necesitas?'])
  end

  it 'dice que ya no o ya lo atiende una persona: no se pasa después' do
    interested!
    TrackingCampaigns::EmailChoiceAnswers.outcomes(tracking.reload).apply('not_now', 'mejor ya no')
    expect(tracking.reload.motor2_state).not_to have_key('lead')
    tracking.update!(outcome: nil, status: 'paused', motor2_state: tracking.motor2_state.merge('lead' => 'asking'))
    TrackingCampaigns::QuietLeads.call(4.hours.from_now)
    expect(opportunities).to be_empty
  end

  it 'pide una persona a media plática: se pasa ya y también queda la oportunidad' do
    interested!
    says('quiero hablar con una persona', answer('Claro'))
    expect(tracking.reload.outcome).to eq('handed_off')
    expect(opportunities.count).to eq(1)
  end

  context 'when la campaña es de antes (sin preguntas ni oportunidad)' do
    let(:lead) { nil }

    it 'se pasa de inmediato, como siempre, sin crear nada' do
      says('me interesa', tool_call('le_interesa', resumen: 'Quiere clima'), answer('¡Con gusto! En un momento te contactan.'))
      expect(tracking.reload.outcome).to eq('relayed: person')
      expect(opportunities).to be_empty
      expect(campaign.brief).not_to have_key('lead')
    end
  end

  # 2026-12-18: Ofrecer y Vender productos (kind offer) también pueden llevar preguntas y oportunidad.
  context 'when es Vender productos con preguntas y oportunidad' do
    let(:brief) { { 'kind' => 'offer', 'offer_goal' => 'relay', 'relay' => 'person', 'relay_user_id' => seller.id, 'lead' => lead } }

    it 'le hace sus preguntas, lo pasa y crea la oportunidad; Resultados lo cuenta como logrado' do
      expect(campaign.brief['lead']).to include('ask' => true, 'opportunity' => true)
      expect(interested!).to end_with('¿Qué necesitas?')

      extracted(1 => 'veinte cajas', 2 => 'esta semana')
      says('veinte cajas, esta semana', answer('¡Perfecto!'))
      expect(tracking.reload.outcome).to eq('relayed: person')
      expect(opportunities.sole.description).to include('¿Qué necesitas? veinte cajas')
      expect(TrackingCampaigns::Motor2Results.new(campaign).call[:kind]).to include(achieved: 1, opportunities: 1)
    end
  end

  context 'when es Vender productos sin preguntas (como antes)' do
    let(:brief) { { 'kind' => 'offer', 'offer_goal' => 'relay', 'relay' => 'person', 'relay_user_id' => seller.id } }

    it 'lo pasa de inmediato y «Lo lograron» ya cuenta al que se pasó' do
      says('me interesa', tool_call('le_interesa', resumen: 'Quiere cajas'), answer('¡Con gusto! En un momento te contactan.'))
      expect(tracking.reload.outcome).to eq('relayed: person')
      expect(opportunities).to be_empty
      results = TrackingCampaigns::Motor2Results.new(campaign).call
      expect(results[:kind]).to include(achieved: 1)
      expect(results[:funnel]).not_to have_key(:opportunities)
    end
  end

  context 'when lo recibe un agente que ya crea la oportunidad' do
    let(:brief) { { 'kind' => 'appointments', 'offer_goal' => 'relay', 'relay' => 'agent', 'lead' => lead.merge('ask' => false) } }

    it 'la crea él, no la campaña (no salen dos)' do
      settings = { 'qualify_actions' => ['opportunity'], 'question_list' => ['¿Qué buscas?'] }
      Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Prospectos', enabled: true, inbox_ids: [inbox.id], settings: settings },
                                  user: admin).save
      says('me interesa', tool_call('le_interesa', resumen: 'Quiere clima'), answer('[SIN_MENSAJE]'))
      expect(tracking.reload.outcome).to eq('relayed: Prospectos')
      expect(opportunities).to be_empty
    end
  end

  context 'when agenda la cita' do
    let(:brief) { { 'kind' => 'appointments', 'offer_goal' => 'appointment', 'lead' => lead } }

    it 'primero las preguntas, luego los horarios; al agendar crea la oportunidad una sola vez' do
      allow_any_instance_of(Motor2::Functions::CampaignSeller).to receive(:appointment?).and_return(true) # rubocop:disable RSpec/AnyInstance
      allow_any_instance_of(Motor2::Skills::Appointments).to receive(:on?).and_return(true) # rubocop:disable RSpec/AnyInstance
      expect(says('me interesa', tool_call('ver_horarios'), answer('¡Va! ¿Qué necesitas?'))).to end_with('¿Qué necesitas?')
      extracted(1 => 'clima', 2 => 'ya')
      says('clima, ya', answer('Tengo el lunes a las 10. ¿Te queda?'))
      expect(tracking.reload).to have_attributes(outcome: nil)
      expect(tracking.motor2_state['lead']).to eq('done')

      meeting = instance_double(CaseMeeting, starts_at: 1.day.from_now, organizer: seller, organizer_id: seller.id)
      outcomes = TrackingCampaigns::EmailChoiceAnswers.outcomes(tracking.reload)
      2.times { outcomes.booked(meeting) }
      expect(opportunities.sole).to have_attributes(assignee: seller)
      expect(opportunities.sole.description).to include('Agendó una cita', 'clima')
    end
  end

  describe 'lo que revisa antes de lanzar' do
    def items = TrackingCampaigns::Motor2Check.new(campaign).call.index_by { |i| i[:key] }

    it 'dice cuántas preguntas hace y qué oportunidad crea' do
      expect(items[:lead_questions]).to include(level: 'ok', text: a_string_including('2 preguntas'))
      expect(items[:lead_opportunity]).to include(level: 'ok', text: a_string_including('Venta ZZ'))
    end

    it 'sin preguntas o sin tipo de oportunidad avisa, pero deja lanzar' do
      campaign.update!(brief: campaign.brief.merge('lead' => lead.merge('questions' => [])))
      account.case_types.where(case_class: :commercial).update_all(case_class: :support) # rubocop:disable Rails/SkipsModelValidations
      expect(items.slice(:lead_questions, :lead_opportunity).values.pluck(:level)).to eq(%w[warning warning])
    end
  end
end
