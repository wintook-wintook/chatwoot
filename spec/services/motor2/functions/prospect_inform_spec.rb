# frozen_string_literal: true

require 'rails_helper'

# «Atención a prospectos» que informa y no califica (Motor2::Functions::ProspectInform). OpenAI no se llama.
RSpec.describe Motor2::Functions::ProspectInform do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'John') }
  let(:seller) { create(:user, account: account, role: :agent, name: 'Ana López') }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Mario Pérez') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, assignee: nil) }
  let(:base) do
    { 'objective' => 'collect', 'question_list' => ['¿Qué carrera le interesa?', '¿Tiene otra duda o ya quiere inscribirse?'], 'tone' => 'formal',
      'handoff_user_id' => seller.id, 'required_contact' => %w[email], 'qualify_actions' => %w[opportunity appointment], 'welcome' => '',
      'closing_message' => '', 'handoff_message' => '', 'follow_up' => { 'nudges' => 2, 'template_days' => 1 }, 'human' => 'now' }
  end
  let(:settings) { base.merge('attend_mode' => 'inform') }
  let!(:agent) { save_agent(settings) }

  def save_agent(answers, template: nil)
    Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Escuela', display_name: 'Dani', enabled: true, inbox_ids: [inbox.id],
                                           settings: answers }, user: admin, template: template).save
  end

  def answer(text) = { 'role' => 'assistant', 'content' => text }

  def stub_model(*replies)
    allow_any_instance_of(Motor2::Runner).to receive(:complete).and_return(*replies) # rubocop:disable RSpec/AnyInstance
  end

  def incoming(text)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :incoming, content: text, sender: contact)
  end

  def reply_to(text) = Motor2::ReplyJob.perform_now(incoming(text).id)

  def tracking = ContactTracking.find_by(conversation_id: conversation.id)

  def sent = conversation.messages.where(private: false, message_type: :outgoing).order(:id).pluck(:content)

  def runner(template = agent, history: [], state: {})
    Motor2::Runner.new(Motor2::Config.new(template.reload), state: Motor2::State.new(state), history: history).tap do |turn|
      turn.instance_variable_set(:@skills, Motor2::Skills.for(turn))
    end
  end

  def system_prompt(turn) = Motor2::Prompt.new(turn, turn.instance_variable_get(:@skills)).system

  def tool_names(turn) = turn.send(:tool_definitions).map { |t| t.dig(:function, :name) }

  before do
    create(:integrations_hook, account: account, app_id: 'openai', status: 'enabled', settings: { 'api_key' => 'sk-test' })
    allow_any_instance_of(Motor2::AnswerCheck).to receive_messages(answers?: true, about_business?: false) # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Motor2::AnswerExtractor).to receive(:call).and_return({}) # rubocop:disable RSpec/AnyInstance
  end

  describe 'solo informar' do
    it 'sin preguntas, sin calificar y sin «objetivo cumplido»', :aggregate_failures do
      turn = runner
      expect(tool_names(turn)).not_to include('guardar_respuesta', 'prospecto_calificado', 'objetivo_cumplido', 'agendar_cita')
      expect(system_prompt(turn)).not_to match(/calificado|\bcalificar\b|pregunta pendiente|temperatura|DATOS OBLIGATORIOS|¿Qué carrera le interesa/i)
      expect(system_prompt(turn)).to include('No haces cuestionario', 'TU OBJETIVO: Atender a quien escribe')
      expect(turn.send(:pending_question)).to be_nil
    end

    it 'sin la opción, el mismo agente sigue calificando igual', :aggregate_failures do
      turn = runner(save_agent(base, template: agent))
      expect(tool_names(turn)).to include('guardar_respuesta', 'prospecto_calificado')
      expect(system_prompt(turn)).to include('PREGUNTAS PARA CALIFICARLO', '1. «¿Qué carrera le interesa?»', 'pregunta que quedó pendiente')
      expect(turn.send(:pending_question)).to eq('¿Qué carrera le interesa?')
    end

    it 'no le agrega preguntas, sigue activo y programa los recordatorios aunque no pregunte', :aggregate_failures do
      stub_model(answer('La duración es de 3 años.'))
      expect { reply_to('¿Cuánto dura?') }.to have_enqueued_job(Motor2::FollowUpJob)
      expect(sent).to eq(['La duración es de 3 años.'])
      expect(tracking).to have_attributes(status: 'active')
      expect(conversation.reload.label_list).to be_empty
    end

    it 'no ofrece otra vez la liga que ya mandó o acaba de ofrecer', :aggregate_failures do
      check = lambda do |before, text, from: agent|
        turn = runner(from)
        turn.instance_variable_set(:@said_before, before)
        turn.send(:ensure_no_repeated_offer, [], text)
      end
      expect(check.call([], 'Dura 3 años. ¿Le comparto la liga?')).to eq('Dura 3 años. ¿Le comparto la liga?')
      expect(check.call(['Cuesta $1. ¿Desea la liga?'], 'Dura 3 años. ¿Le comparto la liga?')).to eq('Dura 3 años.')
      expect(check.call([], "Aquí: https://a.mx/1\n\n¿Le envío la liga?")).to eq('Aquí: https://a.mx/1')
      expect(check.call(['¿Desea la liga?'], 'Dura 3 años. ¿Qué carrera le interesa?')).to eq('Dura 3 años. ¿Qué carrera le interesa?')
      other = save_agent(base, template: agent)
      expect(check.call(['¿Desea la liga?'], 'Dura 3 años. ¿Le comparto la liga?', from: other)).to eq('Dura 3 años. ¿Le comparto la liga?')
    end

    it 'un agente que sí califica no programa recordatorios si no preguntó nada' do
      function = runner(save_agent(base, template: agent)).config.function
      expect(Motor2::FollowUp.informs?(function)).to be(false)
    end
  end

  describe 'la despedida de la empresa' do
    let(:farewell) { "Agradezco que se haya contactado con NeoClase, ¡que se la pase genial!\n\nQuedamos a sus órdenes: 55 6857 4646 (https://maps.app.goo.gl/abc)." }
    let(:settings) { base.merge('attend_mode' => 'inform', 'farewell_message' => farewell) }

    it 'va tal cual, con sus renglones, y la conversación sigue abierta y atendida', :aggregate_failures do
      stub_model(answer('Dura 3 años.'))
      reply_to('¿Cuánto dura?')
      clear_enqueued_jobs
      expect { reply_to('Gracias, es todo') }.not_to have_enqueued_job(Motor2::FollowUpJob)
      expect(sent.last).to eq(farewell)
      expect(tracking).to have_attributes(status: 'active', outcome: nil)
      expect(conversation.reload).to have_attributes(status: 'open', assignee_id: nil)

      stub_model(answer('Sí, es en línea.'))
      expect { reply_to('¿Y es en línea?') }.to have_enqueued_job(Motor2::FollowUpJob)
      expect(sent.last).to eq('Sí, es en línea.')
    end

    it 'si agradece otra vez no se la repite', :aggregate_failures do
      stub_model(answer('Dura 3 años.'))
      ['¿Cuánto dura?', 'Gracias', 'gracias, igualmente'].each { |text| reply_to(text) }
      expect(sent.last(2)).to eq([farewell, 'Con gusto. Quedamos a sus órdenes.'])
    end

    it 'ya no puede descartar; sin despedida propia, sí', :aggregate_failures do
      expect(tool_names(runner)).not_to include('descartar')
      expect(tool_names(runner(save_agent(base, template: agent)))).to include('descartar')
    end

    it 'solo si el mensaje entero se despide', :aggregate_failures do
      ['Gracias, es todo', 'ok muchas gracias por la información', 'No, gracias', 'Muy amable, gracias. Hasta luego', 'luego le escribo',
       'Gracias señorita', 'Ah ok gracias.', 'Órale, muchas gracias', 'es todo por el momento', 'Gracias, que tenga buen día'].each do |t|
        expect(Motor2::Goodbye.said?(t)).to be(true),
                                            t
      end
      ['Gracias, ¿y el horario?', 'No me interesa, gracias', 'Sí, gracias', 'gracias me interesa Derecho', 'ok', 'Buenas tardes', 'hola',
       'lo voy a pensar, gracias', 'Gracias, ya me inscribí', 'Perfecto'].each { |t| expect(Motor2::Goodbye.said?(t)).to be(false), t }
    end
  end

  describe 'el contacto del asesor' do
    let(:share) { 'Con gusto. Nuestra compañera le puede apoyar por WhatsApp al 55 6857 4646, de 8 a 16 h.' }
    let(:settings) { base.merge('attend_mode' => 'inform', 'after_handoff' => 'share', 'handoff_message' => share) }

    it 'lo da tal cual, sin pasar, asignar ni pausar', :aggregate_failures do
      stub_model(answer('Dura 3 años.'))
      reply_to('¿Cuánto dura?')
      reply_to('Quiero hablar con un asesor')
      expect(sent.last).to eq(share)
      expect(conversation.reload).to have_attributes(assignee_id: nil, status: 'open')
      expect(tracking).to have_attributes(status: 'active', outcome: nil)
      expect(conversation.messages.where(private: true)).to be_empty
      stub_model(answer('Es en línea.'))
      reply_to('¿Es en línea?')
      expect(sent.last).to eq('Es en línea.')
    end

    it 'si además pregunta algo, contesta y agrega el contacto; no promete que le escriben', :aggregate_failures do
      stub_model(answer('Dura 3 años.'))
      reply_to('¿Cuánto dura?')
      stub_model(answer('La titulación cuesta lo que marca su ficha. Un asesor se pondrá en contacto con usted.'))
      reply_to('Quiero hablar con un asesor porque necesito saber muy bien cuánto me va a costar la titulación de la carrera')
      expect(sent.last).to eq("La titulación cuesta lo que marca su ficha.\n\n#{share}")
    end

    it 'el agente no tiene cómo pasarlo y sabe cuál es el contacto', :aggregate_failures do
      expect(tool_names(runner)).not_to include('pasar_a_humano')
      expect(system_prompt(runner)).to include('SI PIDE UNA PERSONA', "CONTACTO DEL ASESOR: #{share}")
      expect(system_prompt(runner)).not_to include('pasar_a_humano')
    end

    it 'sin el mensaje con el contacto, lo pasa como siempre' do
      expect(tool_names(runner(save_agent(settings.merge('handoff_message' => ''), template: agent)))).to include('pasar_a_humano')
    end

    it 'también con un agente que sí califica: da el contacto y sigue con sus preguntas', :aggregate_failures do
      save_agent(base.merge('after_handoff' => 'share', 'handoff_message' => share), template: agent)
      stub_model(answer('Hola. ¿Qué carrera le interesa?'))
      reply_to('Hola')
      reply_to('pásame con una persona')
      expect(sent.last).to eq(share)
      expect(tracking.status).to eq('active')
    end
  end
end
