# frozen_string_literal: true

require 'rails_helper'

# proyecto@ai_agent_attachments — {{nombre}} en una rama CON fuente. El nombre del archivo
# viene de una columna de la hoja (cuenta 568, «imagen promocion», 30/09/2026): antes el
# token le llegaba literal al cliente.
RSpec.describe KnowledgeBaseResponseService do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Ana Pérez') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:message) do
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: contact,
                     content: '¿Qué beca tiene Derecho?')
  end
  let(:source) do
    create(:knowledge_source, account: account, source_type: 'google_sheet', name: 'CATALOGO DE CARRERAS',
                              config: { 'sheet_mode' => 'faq' })
  end
  let(:fila) do
    KnowledgeItem.new(title: 'CATALOGO DE CARRERAS — fila 3',
                      content: "carrera: Derecho\nPRIMERA BECA: 28%\nimagen promocion: imagen_promo2")
  end
  let(:template) { create(:tracking_template, account: account) }
  let!(:adjunto) { create(:ai_agent_attachment, tracking_template: template, account: account, name: 'imagen_promo2') }
  let(:tracking) do
    create(:contact_tracking, account: account, contact: contact, inbox: inbox, tracking_template: template,
                              complementary_prompt: 'Si hay imagen promocion, envíala.')
  end
  let(:chat_url) { 'https://api.openai.com/v1/chat/completions' }

  before do
    create(:integrations_hook, :openai, account: account)
    stub_request(:post, chat_url).to_return(
      status: 200, body: { choices: [{ message: { content: 'Derecho tiene 28% de beca. {{imagen_promo2}}' } }] }.to_json
    )
  end

  def contestar
    described_class.new(message, tracking: tracking, branch: nil).tap do |service|
      allow(service).to receive(:search_items).and_return([fila])
    end.send(:perform_sheet_faq, message.content, source)
    conversation.messages.outgoing.last
  end

  it 'manda el archivo del Agente IA y el cliente no ve el {{…}}' do
    enviado = contestar

    expect(enviado.content).to include('Derecho tiene 28% de beca.')
    expect(enviado.content).not_to include('{{')
    expect(enviado.attachments.first.file.blob).to eq(adjunto.file.blob)
  end

  it 'le dice al modelo cómo pedir el archivo, porque el agente tiene archivos' do
    contestar

    body = nil
    expect(a_request(:post, chat_url).with { |r| body = JSON.parse(r.body) }).to have_been_made
    expect(body['messages'].first['content']).to include('ENVÍO DE ARCHIVOS')
  end

  it 'guarda en el historial que ya lo mandó, no el token: si no, lo reenvía en cada turno' do
    contestar

    respuesta = conversation.reload.additional_attributes['kb_history'].last['a']
    expect(respuesta).to include('(archivo enviado: imagen_promo2)')
    expect(respuesta).not_to include('{{')
  end

  it 'un nombre que el agente no tiene no se manda, pero tampoco llega literal' do
    stub_request(:post, chat_url).to_return(
      status: 200, body: { choices: [{ message: { content: 'Derecho tiene 28%. {{imagen_promo9}}' } }] }.to_json
    )

    enviado = contestar

    expect(enviado.content).not_to include('{{')
    expect(enviado.attachments).to be_empty
  end

  # 11/11/2026 (cuenta 1128, conv 168): el modelo copió la marca del historial para mandar
  # una imagen nueva y al cliente le llegó «(archivo enviado: inbeca1mat)» sin la imagen.
  describe 'cuando el modelo escribe «(archivo enviado: nombre)»' do
    def responde(texto)
      stub_request(:post, chat_url).to_return(
        status: 200, body: { choices: [{ message: { content: texto } }] }.to_json
      )
    end

    it 'manda el archivo si aún no salió en la conversación y no deja la marca' do
      responde("Derecho tiene 28% de beca.\n\n(archivo enviado: imagen_promo2)\n\n¿Te interesa?")

      enviado = contestar

      expect(enviado.content).not_to include('archivo enviado')
      expect(enviado.content).to include('Derecho tiene 28% de beca.', '¿Te interesa?')
      expect(enviado.attachments.first.file.blob).to eq(adjunto.file.blob)
    end

    it 'no lo reenvía si ya salió en la conversación, y tampoco deja la marca' do
      contestar # primer envío con {{imagen_promo2}}
      responde('Como te comenté, 28%. (archivo enviado: imagen_promo2)')

      enviado = contestar

      expect(enviado.content).to start_with("Como te comenté, 28%.\n")
      expect(enviado.content).not_to include('archivo enviado')
      expect(enviado.attachments).to be_empty
    end

    it 'borra la marca de un nombre que el agente no tiene' do
      responde('Derecho tiene 28%. (archivo enviado: otra_cosa)')

      enviado = contestar

      expect(enviado.content).to start_with("Derecho tiene 28%.\n")
      expect(enviado.content).not_to include('archivo enviado')
      expect(enviado.attachments).to be_empty
    end
  end

  # 21/11/2026 (Seminuevos Valera): el archivo marcado «con la ruta X» salía solo si el modelo
  # escribía {{nombre}}, y la imagen de Atemajac no salía en dos de tres pruebas.
  describe 'archivo con la regla «con la ruta X»' do
    let(:rama) { ContactTrackings::RouteMap.parse('@ruta(becas: beca de una carrera): {{hoja: CATALOGO DE CARRERAS}}').routes.first }

    before do
      template.update!(resources: { 'files' => { 'imagen_promo2' => { 'ask' => true, 'routes' => ['becas'] } } })
      stub_request(:post, chat_url).to_return(
        status: 200, body: { choices: [{ message: { content: 'Derecho tiene 28% de beca.' } }] }.to_json
      )
    end

    def contestar_en(branch)
      service = described_class.new(message, tracking: tracking, branch: branch)
      allow(service).to receive(:search_items).and_return([fila])
      service.instance_variable_set(:@route, branch)
      service.send(:perform_sheet_faq, message.content, source)
      conversation.messages.outgoing.last
    end

    it 'lo manda aunque el modelo no escriba {{…}}, y una sola vez por conversación' do
      primero = contestar_en(rama)
      expect(primero.attachments.first.file.blob).to eq(adjunto.file.blob)
      expect(primero.content).to start_with('Derecho tiene 28% de beca.')
      expect(primero.content).not_to include('{{')

      expect(contestar_en(rama).attachments).to be_empty
    end

    it 'en otra rama no lo manda' do
      expect(contestar_en(nil).attachments).to be_empty
    end
  end

  # 28/11/2026: con la regla solo en el system prompt, el prompt del agente («ofrece 3
  # opciones») le ganaba y el modelo adivinaba el auto de la foto.
  it 'con una imagen en el mensaje, el recordatorio va junto a la pregunta del cliente' do
    message.attachments.new(account_id: account.id, file_type: :image)
    contestar

    body = nil
    expect(a_request(:post, chat_url).with { |r| body = JSON.parse(r.body) }).to have_been_made
    pregunta = body['messages'].last['content']
    expect(pregunta).to include('[el cliente envió una imagen]', ContactTrackings::MediaNote::TURN_NOTE)
    expect(body['messages'].first['content']).to include('lo que ya se habló en la conversación')
  end

  it 'sin imagen no hay recordatorio' do
    contestar

    body = nil
    expect(a_request(:post, chat_url).with { |r| body = JSON.parse(r.body) }).to have_been_made
    expect(body['messages'].last['content']).not_to include('NO PUEDES VER')
  end
end
