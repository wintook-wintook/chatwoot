# frozen_string_literal: true

require 'rails_helper'

# «Atención a prospectos» — lo que salió del análisis del 2026-12-08: frases que conectan bien con la pregunta, sin
# repetir «me faltan N», la pregunta en minúscula después de coma, el recordatorio que no copia la pregunta, siempre
# alguien a quien pasarlo, lo más parecido del Catálogo, horarios repartidos y las fuentes vacías aparte.
RSpec.describe Motor2::Functions::Prospects do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'John') }
  let(:inbox) { create(:inbox, account: account) }

  def save_agent(answers)
    Motor2::Functions::Form.new(account, { kind: 'prospects', name: "Prospectos #{SecureRandom.hex(3)}", enabled: false,
                                           inbox_ids: [], settings: answers }, user: admin).save
  end

  describe 'cómo conecta la pregunta pendiente (Motor2::QuestionGuard)' do
    let(:guard) do
      Class.new do
        include Motor2::QuestionGuard
        public :bridged?, :lower_after_comma
      end.new
    end

    it 'una frase que introduce la pregunta ya conecta: no se parte ni se le agrega otra', :aggregate_failures do
      expect(guard.bridged?('No tengo el precio aquí. Para empezar, ¿qué negocio tienes?')).to be true
      expect(guard.bridged?('Claro, te cuento, ¿qué negocio tienes?')).to be true
      expect(guard.bridged?('No tengo el precio aquí. ¿Qué negocio tienes?')).to be false
    end

    it 'al descartar o pasarlo, la despedida no sigue con la pregunta de la lista ni con «Si te parece, seguimos»' do
      flow_guard = Class.new do
        include Motor2::QuestionGuard
        public :without_flow_question

        def qualify_skill = Struct.new(:questions).new([{ ask: '¿Qué tipo de negocio tienes?' }])
      end.new
      text = 'Este canal es para atender clientes. Si te parece, seguimos. ¿Qué tipo de negocio tienes?'
      expect(flow_guard.without_flow_question(text)).to eq('Este canal es para atender clientes.')
    end

    it 'no repite el agradecimiento del mensaje anterior (salvo con su nombre)', :aggregate_failures do
      before = [{ role: 'assistant', content: 'Perfecto, gracias por compartirlo. ¿Qué usas hoy?' }]
      polish = Class.new do
        include Motor2::QuestionGuard
        public :without_repeated_thanks
      end.new
      expect(polish.without_repeated_thanks(before, 'Gracias por compartirlo. ¿Para cuándo?')).to eq('¿Para cuándo?')
      expect(polish.without_repeated_thanks(before, 'Gracias, Roberto. Te escriben hoy.')).to eq('Gracias, Roberto. Te escriben hoy.')
    end

    it 'la pregunta después de coma va en minúscula; los nombres en medio no se tocan' do
      expect(guard.lower_after_comma('Hola, Sofía, ¿Qué tipo de negocio tienes?')).to eq('Hola, Sofía, ¿qué tipo de negocio tienes?')
      expect(guard.lower_after_comma('Listo. ¿Qué día te queda?')).to eq('Listo. ¿Qué día te queda?')
    end
  end

  it 'no repite cuántas preguntas faltan si ya lo dijo en su mensaje anterior' do
    flow = Class.new { include Motor2::Skills::QualifyFlow }.new
    flow.instance_variable_set(:@last_agent, 'Entiendo. Para avanzar, solo me faltan 2 preguntas. ¿Qué buscas?')
    expect(flow.send(:counted_bridge?, 2)).to be false
    flow.instance_variable_set(:@last_agent, 'Hola, ¿qué buscas?')
    expect(flow.send(:counted_bridge?, 2)).to be true
  end

  it 'nadie a quien pasarlo: se le pasa a quien guarda el agente (también al cliente sin responsable)' do
    agent = save_agent({ 'question_list' => ['¿Qué buscas?'] })
    expect(agent.motor2['answers']).to include('handoff_user_id' => admin.id, 'client_user_id' => admin.id)
    team = create(:team, account: account)
    agent = save_agent({ 'handoff_team_id' => team.id, 'client_user_id' => admin.id })
    expect(agent.motor2['answers']).not_to have_key('handoff_user_id')
  end

  describe 'Catálogo: si no hay lo que busca (Motor2::Skills::Recommend)' do
    let(:turn) { instance_double(Motor2::Runner, state: Motor2::State.new({}), seen: [], evidence: [], trace: Motor2::Trace.new) }

    before { account.catalog_items.create!(name: 'Corte de dama', kind: :service, price: 300, currency: 'MXN') }

    def recommend(no_match)
      agent = save_agent({ 'price_source' => 'catalog', 'no_match' => no_match })
      allow(turn).to receive(:config).and_return(Motor2::Config.new(agent))
      allow(turn).to receive(:attach_blob)
      Motor2::Skills::Recommend.new(turn)
    end

    it 'lo más parecido (sin el presupuesto) o pasarlo a un asesor', :aggregate_failures do
      result = recommend('similar').call('recomendar', { 'lo_que_busca' => 'corte', 'presupuesto' => 50 })
      expect(result[:opciones].pluck(:nombre)).to eq(['Corte de dama'])
      expect(result[:nota]).to include('lo más parecido')
      result = recommend('advisor').call('recomendar', { 'lo_que_busca' => 'corte', 'presupuesto' => 50 })
      expect(result).to include(opciones: [])
      expect(result[:nota]).to include('pasar_a_humano')
    end
  end

  it 'los horarios de la cita se ofrecen repartidos (Motor2::SlotSpread)' do
    start = Time.zone.parse('2026-12-09 09:00')
    list = (0..10).map { |i| { slot: start + (i * 30).minutes } } + [{ slot: start + 1.day }]
    expect(Motor2::SlotSpread.call(list, 3).pluck(:slot)).to eq([start, start + 2.hours, start + 4.hours])
    expect(Motor2::SlotSpread.call(list.first(2), 3).size).to eq(2)
  end

  it 'las fuentes sin contenido salen marcadas (Motor2::SourceMap)' do
    sheet = account.knowledge_sources.create!(name: 'Autos', source_type: 'google_sheet', status: 'active')
    entry = Motor2::SourceMap.new(account).entries(["google_sheet:#{sheet.id}"]).first
    expect(entry).to include(empty: true)
  end

  describe 'Precios y cotización (Motor2::Functions::ProspectPriceFlow)' do
    before { account.catalog_items.create!(name: 'Licencia', kind: :service, price: 500, currency: 'MXN') }

    def function(answers) = Motor2::Config.new(save_agent(answers)).function

    it 'una sola elección decide precio, cotización y «tu cotización»', :aggregate_failures do
      quote = function('price_source' => 'catalog', 'price_flow' => 'quote', 'quote' => { 'mode' => 'send' })
      expect([quote.quote_mode, quote.quote_cart?, quote.effective_price_mode, quote.cart_word])
        .to eq(['send', true, 'always', 'cotización'])
      advisor = function('price_source' => 'catalog', 'price_flow' => 'advisor', 'quote' => { 'mode' => 'send' })
      expect([advisor.quote_mode, advisor.quote_cart?, advisor.effective_price_mode]).to eq(['draft', false, 'advisor'])
      none = function('price_source' => 'catalog', 'price_flow' => 'none', 'quote' => { 'mode' => 'send', 'cart' => true })
      expect([none.quote_mode, none.quote_cart?]).to eq(['off', false])
    end

    it 'con precios fuera del Catálogo da el precio, pero la cotización formal la hace el asesor', :aggregate_failures do
      sheet = function('price_source' => 'canned', 'price_flow' => 'quote', 'quote' => { 'mode' => 'draft' })
      expect([sheet.quote_mode, sheet.effective_price_mode]).to eq(%w[off always])
      expect(sheet.prompt).to include('Cotización formal: no la armas tú')
    end

    it 'con «No contesta dudas» no da precios ni cotiza, aunque haya elegido otra cosa' do
      quiet = function('doubts' => 'defer', 'price_source' => 'catalog', 'price_flow' => 'quote', 'quote' => { 'mode' => 'send' })
      expect([quiet.price_flow, quiet.quote_mode, quiet.effective_price_mode]).to eq(%w[none off advisor])
    end

    it 'si pide la cotización antes de terminar las preguntas, primero las preguntas (salvo que lo elija así)', :aggregate_failures do
      expect(function('price_source' => 'catalog', 'price_flow' => 'quote', 'quote' => { 'mode' => 'draft' }).quote_after_questions?)
        .to be true
      expect(function('price_source' => 'catalog', 'price_flow' => 'quote',
                      'quote' => { 'mode' => 'draft', 'after_questions' => false }).quote_after_questions?).to be false
      expect(function('price_source' => 'catalog', 'quote' => { 'mode' => 'draft' }).quote_after_questions?).to be false
    end

    it 'los agentes de antes (sin la elección) siguen como estaban' do
      old = function('price_source' => 'catalog', 'price_mode' => 'advisor', 'quote' => { 'mode' => 'send', 'cart' => true })
      expect([old.quote_mode, old.quote_cart?, old.effective_price_mode, old.cart_word]).to eq(['send', true, 'advisor', 'cuenta'])
    end
  end

  describe 'la cotización espera a las preguntas (Motor2::Skills::QuoteHold)' do
    let(:hold) do
      Class.new do
        include Motor2::Skills::QuoteHold
        public :hold_quote?, :note_quote_asked

        attr_accessor :state, :turn, :function

        def missing_contact = []
      end.new
    end
    let(:flow) { instance_double(Motor2::Skills::Qualify, pending_now: [{ ask: '¿Para cuándo?' }]) }

    before do
      hold.state = {}
      hold.function = instance_double(described_class, quote_after_questions?: true)
    end

    def say(text) = hold.instance_variable_set(:@turn, instance_double(Motor2::Runner, last_customer: text, qualify_skill: flow))

    it 'la detiene mientras falten preguntas y la deja salir si la vuelve a pedir', :aggregate_failures do
      say('mándame la cotización')
      expect(hold.hold_quote?).to be true
      hold.send(:hold_quote)
      expect(hold.hold_quote?).to be true # mismo mensaje
      say('no quiero contestar, solo mándame la cotización')
      expect(hold.hold_quote?).to be false
    end

    it 'recuerda que la pidió para mandarla al terminar las preguntas' do
      hold.note_quote_asked([{ role: 'user', content: 'Quiero cotización del corte' }])
      expect(hold.state).to include('quote_asked' => true)
    end
  end

  describe 'después de 24 h (Motor2::FollowUpLater)' do
    let(:plan) { { nudges: 2, templates: [], template_days: 2, later: 2 } }
    let(:message) { instance_double(Message, id: 7, created_at: Time.zone.parse('2026-12-08 10:00')) }

    def tracking_on(type) = instance_double(ContactTracking, id: 3, inbox: Inbox.new(channel_type: type), tracking_campaign: nil)

    it 'en el chat de la página le escribe con sus palabras cada 2 días y después cierra', :aggregate_failures do
      tracking = tracking_on('Channel::WebWidget')
      expect(Motor2::FollowUpLater.later?(tracking, plan)).to be true
      expect(Motor2::FollowUpLater.later_times(message, plan, tracking)).to eq([message.created_at + 2.days, message.created_at + 4.days])
      expect { Motor2::FollowUpLater.later_step(tracking, message, 0, plan) }
        .to have_enqueued_job(Motor2::FollowUpJob).with(3, 7, Motor2::FollowUpLater::LATER_STEP).at(message.created_at + 2.days)
      expect { Motor2::FollowUpLater.later_step(tracking, message, 2, plan) }
        .to have_enqueued_job(Motor2::FollowUpJob).with(3, 7, Motor2::FollowUp::END_STEP).at(message.created_at + 6.days)
    end

    it 'en WhatsApp, Facebook o Instagram no escribe libre después de 24 h' do
      %w[Channel::Whatsapp Channel::FacebookPage Channel::Instagram].each do |type|
        expect(Motor2::FollowUpLater.later?(tracking_on(type), plan)).to be false
      end
    end

    it 'sin elegirlo (agentes de antes) todo sigue igual' do
      expect(Motor2::FollowUpLater.later?(tracking_on('Channel::WebWidget'), plan.merge(later: 0))).to be false
    end
  end
end
