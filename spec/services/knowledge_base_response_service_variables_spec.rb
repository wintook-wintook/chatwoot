# frozen_string_literal: true

require 'rails_helper'

# proyecto@contact_tracking — lo que va al final del turno de KBase con un Entrenamiento propio:
# el recordatorio de la línea VARIABLES y su estilo (sin «completa y útil»).
RSpec.describe KnowledgeBaseResponseService do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Ana Pérez') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:message) do
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: contact,
                     content: '¿Cuánto cuesta Psicología?')
  end
  let(:chat_url) { 'https://api.openai.com/v1/chat/completions' }
  let(:con_variables) do
    "Agente de admisiones.\n\n[VARIABLES]\nCARRERA=VACÍO|valor\nInicial: CARRERA=VACÍO."
  end

  before do
    create(:integrations_hook, :openai, account: account)
    stub_request(:post, chat_url)
      .to_return(status: 200, body: { choices: [{ message: { content: 'Cuesta $3,221 por materia.' } }] }.to_json)
  end

  def ultimo_mensaje(tracking)
    described_class.new(message, tracking: tracking, branch: nil)
                   .send(:generate_contextual_reply, message.content, 'carrera: Psicología')
    body = nil
    expect(a_request(:post, chat_url).with { |r| body = JSON.parse(r.body) }).to have_been_made
    body['messages'].last['content']
  end

  def tracking_con(prompt)
    create(:contact_tracking, account: account, contact: contact, inbox: inbox, complementary_prompt: prompt)
  end

  it 'con [VARIABLES], el último mensaje pide cerrar con la línea VARIABLES' do
    expect(ultimo_mensaje(tracking_con(con_variables))).to include('«VARIABLES: …»')
  end

  it 'sin [VARIABLES], no hay recordatorio' do
    expect(ultimo_mensaje(tracking_con('Agente de admisiones.'))).not_to include('VARIABLES')
  end

  it 'con Entrenamiento propio manda su estilo, no «completa y útil» ni ofrecer un asesor' do
    enviado = ultimo_mensaje(tracking_con('Agente de admisiones.'))

    expect(enviado).to include(described_class::AGENT_STYLE_RULE)
    expect(enviado).not_to include('completa y útil')
    expect(enviado).not_to include('ofrece pasarlo con un asesor')
  end

  it 'en una conversación nueva le dice que es el primer mensaje' do
    expect(ultimo_mensaje(tracking_con('Agente de admisiones.'))).to start_with(described_class::FIRST_TURN_NOTE)
  end

  it 'con la bienvenida combinada, solo va la nota de la bienvenida (sin «primer mensaje»)' do
    bienvenida = ContactTrackings::WelcomeMessage::Held.new('Hola, Ana. Gracias por tu interés. ¿Qué auto estás buscando?')
    described_class.new(message, tracking: tracking_con('Agente de ventas.'), branch: nil, welcome: bienvenida)
                   .send(:generate_contextual_reply, message.content, 'auto: Forte')
    body = nil
    expect(a_request(:post, chat_url).with { |r| body = JSON.parse(r.body) }).to have_been_made
    enviado = body['messages'].last['content']

    expect(enviado).to start_with(ContactTrackings::WelcomeMessage.model_note(bienvenida.text))
    expect(enviado).not_to include(described_class::FIRST_TURN_NOTE)
    expect(enviado).not_to include(described_class::LATER_TURN_NOTE)
  end

  it 'si el equipo ya escribió, le dice que no es el primer mensaje' do
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                     content: 'Sí, buen día. Soy Danielle.', created_at: 1.minute.ago)
    message

    expect(ultimo_mensaje(tracking_con('Agente de admisiones.'))).to start_with(described_class::LATER_TURN_NOTE)
  end

  describe 'cambio de carrera que el modelo no escribió (SheetLookup::Switch)' do
    let(:tracking) do
      tracking_con(<<~PROMPT)
        Agente de admisiones.
        - Si nombra otra carrera: CARRERA=la nueva, PRECIO_DADO=NO, SIGUIENTE_OFERTA=PRIMERA_BECA.

        [VARIABLES]
        CARRERA=VACÍO|valor
        PRECIO_DADO=NO|SÍ
        SIGUIENTE_OFERTA=PRIMERA_BECA|SEGUNDA_BECA|AGOTADA
        ASESOR=NO|SÍ
        Inicial: CARRERA=VACÍO; PRECIO_DADO=NO; SIGUIENTE_OFERTA=PRIMERA_BECA; ASESOR=NO.
      PROMPT
    end
    let(:switch) do
      ContactTrackings::SheetLookup::Switch.new(variable: 'CARRERA', to: 'Derecho', from: ['Relaciones Internacionales'])
    end

    def carrera
      ContactTrackings::ConversationVariables.current(tracking, conversation.reload)['CARRERA']
    end

    before do
      ContactTrackings::ConversationVariables.apply!(tracking, conversation, 'CARRERA' => 'Licenciatura en Relaciones Internacionales')
    end

    def seguir(respuesta)
      described_class.new(message, tracking: tracking, branch: nil).send(:follow_switch, switch, respuesta)
    end

    it 'si la respuesta ya habla de la nueva, la guarda y reinicia lo que el prompt pide' do
      ContactTrackings::ConversationVariables.apply!(tracking, conversation, 'PRECIO_DADO' => 'SÍ', 'SIGUIENTE_OFERTA' => 'AGOTADA',
                                                                             'ASESOR' => 'SÍ')
      seguir("La Licenciatura en Derecho cuesta $3,221 por materia.\nVARIABLES: CARRERA=Licenciatura en Relaciones Internacionales")

      expect(ContactTrackings::ConversationVariables.current(tracking, conversation.reload))
        .to include('CARRERA' => 'Derecho', 'PRECIO_DADO' => 'NO', 'SIGUIENTE_OFERTA' => 'PRIMERA_BECA', 'ASESOR' => 'SÍ')
    end

    it 'si la respuesta sigue en la anterior, no la cambia' do
      seguir('En Relaciones Internacionales no hay gastos de Derecho.')

      expect(carrera).to eq('Licenciatura en Relaciones Internacionales')
    end

    it 'si el modelo ya la cambió, no la toca' do
      ContactTrackings::ConversationVariables.apply!(tracking, conversation, 'CARRERA' => 'Licenciatura en Derecho')
      seguir('La Licenciatura en Derecho cuesta $3,221 por materia.')

      expect(carrera).to eq('Licenciatura en Derecho')
    end
  end

  it 'sin Entrenamiento, lo de siempre' do
    enviado = ultimo_mensaje(nil)

    expect(enviado).to include('completa y útil')
    expect(enviado).to include('ofrece pasarlo con un asesor')
    expect(enviado).not_to include('Contexto:')
  end
end
