# frozen_string_literal: true

require 'rails_helper'

# «Atención a prospectos» — cuándo pide los datos, qué pasa a un asesor y si sigue contestando (2026-12-24). El modelo se
# sustituye: cada turno dice lo que «contestaría» y qué herramientas usaría.
RSpec.describe Motor2::Skills::QualifyPass do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:state) { Motor2::State.new }
  let(:ask) { '¿Me compartes tu nombre y tu ciudad?' }

  before do
    allow(Motor2::AnswerExtractor).to receive(:new).and_return(instance_double(Motor2::AnswerExtractor, call: {}))
    allow(Motor2::AnswerCheck).to receive(:new).and_return(instance_double(Motor2::AnswerCheck, answers?: true, about_business?: false))
  end

  def agent(settings)
    base = { 'question_list' => ['¿Qué buscas?'], 'required_contact' => %w[name city], 'handoff_message' => '', 'closing_message' => '' }
    Motor2::Functions::Form.new(account, { kind: 'prospects', name: "Prospectos #{SecureRandom.hex(3)}", enabled: false, inbox_ids: [],
                                           settings: base.merge(settings) }, user: admin).save
  end

  def tool(name, args) = { 'role' => 'assistant', 'tool_calls' => [{ 'id' => 'x', 'function' => { 'name' => name, 'arguments' => args.to_json } }] }

  def turn(template, history, *answers)
    runner = Motor2::Runner.new(Motor2::Config.new(template), state: state, history: history)
    allow(runner).to receive(:api_key).and_return('x')
    replies = answers.map { |a| a.is_a?(String) ? { 'role' => 'assistant', 'content' => a } : a }
    allow(runner).to receive(:complete) { replies.size > 1 ? replies.shift : replies.first }
    runner.call
  end

  def said(*texts) = texts.each_with_index.map { |t, i| { role: i.even? ? 'user' : 'assistant', content: t } }

  it 'sin esas respuestas, las instrucciones y herramientas son las de siempre', :aggregate_failures do
    function = Motor2::Config.new(agent({})).function
    expect(function.contact_time).to be_nil
    expect(function.keeps_attending?).to be(false)
    expect(function.handoff_when).to eq('pide hablar con una persona (como dice CÓMO PLATICAS), se molesta o ya es cliente')
    expect(function.prompt).to include('DATOS OBLIGATORIOS')
    result = turn(agent({}), said('Quiero un corte'), tool('prospecto_calificado', { resumen: 'corte', temperatura: 'tibio' }), 'Claro. ¿Tu nombre?')
    expect(result.decision).to be_nil
    expect(state.to_h).not_to include('pass_pending', 'contact_asked', 'passed')
  end

  describe 'antes de pasarlo a un asesor' do
    let(:template) { agent('contact_time' => 'before', 'pass_when' => 'una cotización formal', 'after_handoff' => 'keep') }

    it 'los pide una vez y al siguiente mensaje lo pasa, aunque no los dé y el modelo no lo haga', :aggregate_failures do
      state['answers'] = { '¿Qué buscas?' => 'tinte' }
      expect(Motor2::Config.new(template).function.handoff_when).to include('una cotización formal')
      first = turn(template, said('¿Me haces una cotización formal?'), tool('pasar_a_humano', { motivo: 'cotización' }),
                   'Claro, un asesor te la prepara.')
      expect(first.decision).to be_nil
      expect(first.reply).to end_with(ask)

      second = turn(template, said('¿Me haces una cotización formal?', first.reply, '¿y abren el domingo?'), 'Sí, de 10 a 2.')
      expect(second.decision).to eq(%w[handoff cotización])
      expect(second.reply).to include('Sí, de 10 a 2.', 'asesor')
      expect(second.reply).not_to include(ask)
      expect(state['passed']).to be(true)
      expect(state['pass_pending']).to be_nil
    end

    it 'ya pasado: sin herramientas de pasar, calificar o descartar, y sin preguntas' do
      state['passed'] = true
      runner = Motor2::Runner.new(Motor2::Config.new(template), state: state, history: said('¿tienen estacionamiento?'))
      names = Motor2::Skills.for(runner).flat_map(&:tools).map { |t| t.dig(:function, :name) }
      expect(names).to include('guardar_respuesta')
      expect(names & %w[pasar_a_humano prospecto_calificado descartar]).to be_empty
      expect(turn(template, said('quiero hablar con una persona'), 'Ya está avisado, te escribe por aquí.').decision).to be_nil
    end

    it 'si el modelo pide los datos antes de tiempo, esa pregunta no sale' do
      state['answers'] = { '¿Qué buscas?' => 'tinte' }
      reply = turn(template, said('¿cuánto dura el tinte?'), 'Dura unas dos horas. Para ayudarte mejor, ¿me das tu nombre?').reply
      expect(reply).to eq('Dura unas dos horas.')
      expect(state['contact_asked']).to be_nil
    end
  end

  it 'pide algo que le toca a un asesor y el modelo no lo pasa: lo pasa el código', :aggregate_failures do
    state['answers'] = { '¿Qué buscas?' => 'lote' }
    template = agent('pass_when' => 'una cotización formal, un descuento o el plano', 'contact_time' => 'never', 'after_handoff' => 'keep')
    expect(turn(template, said('¿qué medidas tiene?'), 'Mide 200 m².').decision).to be_nil
    result = turn(template, said('¿me hacen descuentos?'), 'A veces hay promociones. ¿Quieres que te pase con alguien?')
    expect(result.decision).to eq(['handoff', 'Pidió un descuento'])
    expect(result.reply).to eq("A veces hay promociones.\n\nUn asesor te escribe por este chat.")
  end

  it 'al inicio: en la primera respuesta, no en un «hola», y una sola vez', :aggregate_failures do
    template = agent('contact_time' => 'start')
    expect(turn(template, said('hola'), 'Hola. ¿Qué buscas?').reply).not_to include(ask)
    expect(turn(template, said('¿hacen cortes de niño?'), 'Sí, los hacemos.').reply).to end_with(ask)
    expect(turn(template, said('¿hacen cortes de niño?', ask, '¿y tintes?'), 'También. ¿Qué buscas?').reply).not_to include(ask)
  end

  it 'cuando muestra interés: no al preguntar, sí al decir que le interesa', :aggregate_failures do
    state['answers'] = { '¿Qué buscas?' => 'lote' }
    template = agent('contact_time' => 'interest')
    expect(turn(template, said('¿qué lotes tienen?'), 'Tenemos dos.').reply).not_to include(ask)
    expect(turn(template, said('me interesa el lote 3'), 'Buena elección.').reply).to end_with(ask)
  end

  it 'nunca: no los pide y no detienen nada' do
    state['answers'] = { '¿Qué buscas?' => 'corte' }
    result = turn(agent('contact_time' => 'never'), said('quiero un corte'),
                  tool('prospecto_calificado', { resumen: 'corte', temperatura: 'caliente' }), 'Listo, un asesor te escribe.')
    expect(result.decision).to eq(%w[qualified corte])
    expect(result.reply).not_to include('?')
  end

  it '«si» no es el nombre del cliente' do
    turn(agent({}), said('si'), tool('actualizar_contacto', { nombre: 'si', ciudad: 'Tepic' }), 'Gracias.')
    expect(state.contact).to eq('ciudad' => 'Tepic')
  end

  describe 'con una conversación real' do
    let(:contact) { create(:contact, account: account, name: '+52 33 1111') }
    let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }

    def tracking_for(template, memory = {})
      create(:contact_tracking, account: account, contact: contact, conversation: conversation, inbox: inbox, tracking_template: template,
                                status: 'active', motor2_state: memory)
    end

    it 'al pasarlo sigue activo hasta que el asesor escribe; sin la opción, se pausa', :aggregate_failures do
      { '' => 'paused', 'keep' => 'active' }.each do |after, status|
        ContactTracking.where(conversation: conversation).update_all(status: 'completed') # rubocop:disable Rails/SkipsModelValidations
        tracking = tracking_for(agent('after_handoff' => after, 'handoff_user_id' => admin.id))
        Motor2::Outcomes.new(tracking, conversation, Motor2::Config.for(tracking)).apply('handoff', 'pidió un descuento')
        expect(tracking.reload.status).to eq(status)
        expect(tracking.handed_off_at).to be_present
        expect(conversation.reload.assignee_id).to eq(admin.id)
      end
      tracking = ContactTracking.find_by(conversation: conversation, status: 'active')
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, sender: admin,
                       content: 'Hola, soy tu asesor')
      expect(TrackingCampaigns::HandoffAttention.check(tracking)).to be(true)
      expect(tracking.reload.status).to eq('objective_met')
    end

    it 'si ya no contestó cuando le pidió sus datos, se pasa igual; si contestó, no', :aggregate_failures do
      message = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: 'un descuento')
      memory = { 'pass_pending' => { 'kind' => 'handoff', 'reason' => 'descuento' } }
      tracking = tracking_for(agent('contact_time' => 'before', 'after_handoff' => 'keep', 'handoff_user_id' => admin.id), memory)
      Motor2::ContactPassJob.perform_now(tracking.id, message.id - 1)
      expect(tracking.reload.handed_off_at).to be_nil
      Motor2::ContactPassJob.perform_now(tracking.id, message.id)
      expect(tracking.reload.handed_off_at).to be_present
      expect(tracking.motor2_state).to include('passed' => true)
      expect(tracking.motor2_state).not_to have_key('pass_pending')
    end
  end
end
