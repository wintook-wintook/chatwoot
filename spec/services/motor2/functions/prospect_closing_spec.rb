# frozen_string_literal: true

require 'rails_helper'

# «Atención a prospectos» › Al calificar (2026-12-10): lo que hace (oportunidad, cita) aparte de si lo pasa a una
# persona, y los mensajes finales que manda el sistema (vacío = la IA se despide como antes).
RSpec.describe Motor2::Functions::ProspectClosing do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'John') }
  let(:seller) { create(:user, account: account, role: :agent, name: 'Ana López') }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Mario Pérez') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, assignee: nil) }
  let(:closing) { '¡Gracias, {{contacto}}! Tu folio es {{folio}}. {{asesor}} te escribe {{cuando}}.' }

  def save_agent(answers)
    Motor2::Functions::Form.new(account, { kind: 'prospects', name: "Prospectos #{SecureRandom.hex(2)}", display_name: 'Sofi',
                                           enabled: true, inbox_ids: [inbox.id],
                                           settings: { 'welcome' => '', 'question_list' => ['¿Qué buscas?'],
                                                       'handoff_user_id' => seller.id }.merge(answers) }, user: admin).save
  end

  def tool_call(name, args)
    { 'role' => 'assistant', 'content' => nil,
      'tool_calls' => [{ 'id' => "call_#{name}", 'type' => 'function', 'function' => { 'name' => name, 'arguments' => args.to_json } }] }
  end

  def answer(text) = { 'role' => 'assistant', 'content' => text }

  def stub_model(*replies)
    allow_any_instance_of(Motor2::Runner).to receive(:complete).and_return(*replies) # rubocop:disable RSpec/AnyInstance
  end

  def incoming(text)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: text,
                     sender: contact)
  end

  def reply_to(message) = Motor2::ReplyJob.perform_now(message.id)

  def last_sent = conversation.messages.outgoing.where(private: false).order(:id).last&.content

  # Solo armado (sin guardar): varios en la misma bandeja.
  def function(answers)
    template = Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Prueba', inbox_ids: [inbox.id],
                                                      settings: { 'question_list' => ['¿Qué buscas?'] }.merge(answers) },
                                           user: admin).build
    Motor2::Config.new(template).function
  end

  before do
    admin
    create(:integrations_hook, account: account, app_id: 'openai', status: 'enabled', settings: { 'api_key' => 'sk-test' })
    allow_any_instance_of(Motor2::AnswerCheck).to receive_messages(answers?: true, about_business?: true) # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Motor2::AnswerExtractor).to receive(:call).and_return({}) # rubocop:disable RSpec/AnyInstance
  end

  describe 'lo que hace al calificar' do
    it 'un agente de antes (solo objective) se lee igual que funcionaba' do
      expect(function('objective' => 'handoff')).to have_attributes(qualify_actions: [], qualify_handoff?: true)
      expect(function('objective' => 'collect')).to have_attributes(qualify_actions: [], qualify_handoff?: true)
      expect(function('objective' => 'opportunity')).to have_attributes(qualify_actions: ['opportunity'], qualify_handoff?: false)
      expect(function('objective' => 'appointment')).to have_attributes(qualify_actions: ['appointment'], qualify_handoff?: false,
                                                                        appointment?: true)
    end

    it 'oportunidad y además pasarlo: crea la oportunidad Y asigna la conversación (antes era una u otra)' do
      save_agent('qualify_actions' => ['opportunity'], 'qualify_handoff' => true, 'closing_message' => '')
      stub_model(tool_call('prospecto_calificado', { resumen: 'Quiere paneles', temperatura: 'caliente' }), answer('¡Gracias!'))
      expect { reply_to(incoming('Sí, lo quiero')) }.to change(CaseTicket, :count).by(1)
      expect(conversation.reload.assignee_id).to eq(seller.id)
    end

    it 'sin acciones y sin pasarlo: queda calificado y nadie se asigna' do
      save_agent('qualify_actions' => [], 'qualify_handoff' => false, 'closing_message' => '')
      stub_model(tool_call('prospecto_calificado', { resumen: 'Quiere paneles', temperatura: 'tibio' }), answer('¡Gracias!'))
      reply_to(incoming('Sí, lo quiero'))
      expect(conversation.reload).to have_attributes(assignee_id: nil, label_list: include('interesado'))
    end

    # 2026-12-15 (Seminuevos Valera): con «No, el agente sigue atendiéndolo» se cerraba y ya no contestaba.
    it 'sin pasarlo, la plática sigue: el seguimiento no se cierra y no se vuelve a calificar' do
      save_agent('qualify_actions' => [], 'qualify_handoff' => false, 'closing_message' => '¡Gracias, {{contacto}}!')
      stub_model(tool_call('prospecto_calificado', { resumen: 'Quiere paneles', temperatura: 'tibio' }), answer('Va.'))
      reply_to(incoming('Sí, lo quiero'))
      tracking = ContactTracking.find_by(conversation_id: conversation.id)
      expect(tracking).to have_attributes(status: 'active', outcome: start_with('qualified'))
      expect(tracking.motor2_state).to include('qualified' => true, 'closing_sent' => true)

      stub_model(tool_call('prospecto_calificado', { resumen: 'Otra vez', temperatura: 'tibio' }), answer('El Aveo es 2019.'))
      reply_to(incoming('¿Y el Aveo de qué año es?'))
      expect(last_sent).to eq('El Aveo es 2019.')
    end
  end

  describe 'mensaje final' do
    it 'lo manda el sistema después de asignar: con el asesor, el folio y el nombre del cliente' do
      save_agent('qualify_actions' => ['opportunity'], 'qualify_handoff' => true, 'closing_message' => closing)
      stub_model(tool_call('prospecto_calificado', { resumen: 'Quiere paneles', temperatura: 'caliente' }),
                 answer(Motor2::Runner::NO_MESSAGE))
      reply_to(incoming('Sí, lo quiero'))

      folio = CaseTicket.last.folio
      expect(last_sent).to eq("¡Gracias, Mario! Tu folio es #{folio}. Ana López te escribe en un momento.")
    end

    it 'si el cliente preguntó algo, la respuesta va primero y el mensaje final al último' do
      save_agent('qualify_handoff' => true, 'closing_message' => '¡Gracias, {{contacto}}! {{asesor}} te escribe {{cuando}}.')
      stub_model(tool_call('prospecto_calificado', { resumen: 'Quiere paneles', temperatura: 'tibio' }),
                 answer('Sí, la instalación va incluida.'))
      reply_to(incoming('Va. ¿La instalación va incluida?'))
      expect(last_sent).to eq("Sí, la instalación va incluida.\n\n¡Gracias, Mario! Ana López te escribe en un momento.")
    end

    it 'la frase que no aplica no sale (sin oportunidad, no hay folio)' do
      save_agent('qualify_handoff' => true, 'closing_message' => closing)
      stub_model(tool_call('prospecto_calificado', { resumen: 'Quiere paneles', temperatura: 'tibio' }), answer(Motor2::Runner::NO_MESSAGE))
      reply_to(incoming('Sí, lo quiero'))
      expect(last_sent).to eq('¡Gracias, Mario! Ana López te escribe en un momento.')
    end

    it 'al pedir una persona sale el suyo' do
      save_agent('handoff_message' => 'Claro, {{contacto}}. {{asesor}} te escribe {{cuando}}.', 'human' => 'now')
      stub_model(tool_call('pasar_a_humano', { motivo: 'Pide un asesor' }), answer(Motor2::Runner::NO_MESSAGE))
      reply_to(incoming('Quiero hablar con un asesor'))
      expect(last_sent).to eq('Claro, Mario. Ana López te escribe en un momento.')
    end

    it 'si insiste en una persona y el agente no lo pasó, sale solo el de la empresa (sin el respaldo del motor)' do
      agent = save_agent('handoff_message' => 'Claro, {{contacto}}. {{asesor}} te escribe {{cuando}}.',
                         'question_list' => ['¿Qué buscas?', '¿Para cuándo?', '¿Presupuesto?', '¿Ciudad?'])
      stub_model(answer('Claro, con gusto. ¿Qué buscas?'))
      first = Motor2::Probe.new(agent.reload, messages: [{ role: 'user', content: 'quiero hablar con un asesor' }]).call
      stub_model(answer('Te paso en un momento, ¿qué buscas?'), answer(Motor2::Runner::NO_MESSAGE))
      chat = [{ role: 'user', content: 'quiero hablar con un asesor' }, { role: 'assistant', content: '¿Qué buscas?' },
              { role: 'user', content: 'ya te dije, pásame con una persona' }]
      second = Motor2::Probe.new(agent.reload, messages: chat, state: first[:state]).call
      expect(second[:decision]).to eq(['handoff', 'Pidió hablar con una persona.'])
      expect(second[:reply]).to eq('Claro. Ana López te escribe en un momento.')
    end

    it 'vacío: la IA se despide como antes' do
      save_agent('qualify_handoff' => true, 'closing_message' => '')
      stub_model(tool_call('prospecto_calificado', { resumen: 'Quiere paneles', temperatura: 'tibio' }),
                 answer('¡Listo! Ana te escribe en un momento.'))
      reply_to(incoming('Sí, lo quiero'))
      expect(last_sent).to eq('¡Listo! Ana te escribe en un momento.')
    end

    it 'un agente nuevo (Constructor, Dali) trae los mensajes finales por omisión' do
      agent = Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Nuevo', inbox_ids: [inbox.id], settings: {} },
                                          user: admin).save
      expect(agent.motor2['answers']).to include('closing_message' => Motor2::Welcome.default_closing(account, 'qualified'),
                                                 'handoff_message' => Motor2::Welcome.default_closing(account, 'handoff'))
    end
  end

  describe 'con cita' do
    let(:state) { { 'appointments' => [{ 'at' => 'jueves 12 de diciembre, 10:00', 'with' => 'Luis' }] } }
    let(:text) { '¡Listo, {{contacto}}! Tu cita quedó para el {{cita}}. {{asesor}} te atiende.' }

    it 'sin pasarlo: la fecha y quien atiende la cita' do
      fn = function('qualify_actions' => ['appointment'], 'qualify_handoff' => false, 'closing_message' => text)
      out = described_class.new(fn, 'qualified', conversation: conversation, state: state, booked: true).text
      expect(out).to eq('¡Listo, Mario! Tu cita quedó para el jueves 12 de diciembre, 10:00. Luis te atiende.')
    end

    it 'con «pasarlo»: la persona de «¿lo pasa?»; y el mensaje va al agendar, no al calificar' do
      fn = function('qualify_actions' => ['appointment'], 'qualify_handoff' => true, 'closing_message' => text, 'handoff_user_id' => seller.id)
      out = described_class.new(fn, 'qualified', conversation: conversation, state: state, booked: true).text
      expect(out).to end_with('Ana López te atiende.')
      expect(described_class.kind_for(fn, %w[qualified x], booked: false, sent: false)).to be_nil
      expect(described_class.kind_for(fn, nil, booked: true, sent: false)).to eq('qualified')
      expect(described_class.kind_for(fn, nil, booked: true, sent: true)).to be_nil
    end
  end

  # Hallazgos de las pláticas con la IA real (2026-12-10).
  describe 'sin despedidas dobles' do
    it 'quita de lo que escribió la IA su despedida y lo que ya dice el mensaje final; deja lo que contestó' do
      expect(described_class.join('En un momento te atiende un asesor.', 'Claro. Ana te escribe.')).to eq('Claro. Ana te escribe.')
      expect(described_class.join("Cerramos a las 6 pm.\nUn asesor te da seguimiento.", 'Claro.'))
        .to eq("Cerramos a las 6 pm.\n\nClaro.")
      expect(described_class.join('Ya levanté tu caso con folio *C-12*. El equipo de soporte te ayudará pronto.',
                                  'Tu folio es C-12.', 'case')).to eq('Tu folio es C-12.')
    end

    it 'conserva los renglones y las listas de lo que contestó (financiamiento en un solo bloque, 2026-12-15)' do
      reply = "Manejamos estas opciones:\n\n*1. Crédito bancario*\n- Enganche desde 20%\n- Plazos de 12 a 60 meses\n\n" \
              "*2. Crédito directo*\n- Sin checar buró\n\nUn asesor te da seguimiento."
      expect(described_class.join(reply, 'Ana te escribe.'))
        .to eq("Manejamos estas opciones:\n\n*1. Crédito bancario*\n- Enganche desde 20%\n- Plazos de 12 a 60 meses\n\n" \
               "*2. Crédito directo*\n- Sin checar buró\n\nAna te escribe.")
    end

    it 'el de calificado sale una sola vez (se repetía en cada mensaje)' do
      fn = function('closing_message' => '¡Gracias!')
      expect(described_class.kind_for(fn, %w[qualified x], booked: false, sent: false)).to eq('qualified')
      expect(described_class.kind_for(fn, %w[qualified x], booked: false, sent: true)).to be_nil
    end

    it 'sin persona ni equipo elegidos, al pasarlo dice «un asesor» (no se queda en «Claro.»)' do
      fn = function('handoff_message' => 'Claro. {{asesor}} te escribe {{cuando}}.', 'handoff_user_id' => nil)
      allow(fn).to receive(:handoff_target).and_return({ user_id: nil, team_id: nil })
      expect(described_class.new(fn, 'handoff', conversation: nil, state: {}).text).to eq('Claro. Un asesor te escribe en un momento.')
    end

    it 'con «pásalo de inmediato» y mensaje final, la regla ya no le pide despedirse' do
      expect(Motor2::Functions::ProspectRules.block('human' => 'now', 'handoff_message' => 'Claro.'))
        .to include(Motor2::Functions::ProspectRules::HANDOFF_BY_SYSTEM)
      expect(Motor2::Functions::ProspectRules.block('human' => 'now')).to include('despídete')
    end
  end

  describe '.render' do
    it 'quita la frase con una variable vacía y pone mayúscula al inicio de la frase' do
      text = described_class.render('Tu cita: {{cita}}. {{asesor}} te escribe {{cuando}}. 🙌',
                                    { 'asesor' => 'un asesor', 'cuando' => 'en cuanto abramos' })
      expect(text).to eq('Un asesor te escribe en cuanto abramos. 🙌')
    end
  end
end
