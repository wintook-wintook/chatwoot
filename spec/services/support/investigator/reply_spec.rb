require 'rails_helper'

# docs/dali_investiga_en_la_platica_plan.md I3: contesta Dali o una persona, y nada interno le llega al cliente.
RSpec.describe Support::Investigator::Reply do
  let(:kontrolya) { create(:account).tap { |a| a.enable_features!('case_management') } }
  let!(:owner) { create(:user, account: kontrolya, role: :administrator) }
  let(:company) { create(:account, name: 'Acme') }
  let(:asker) { create(:user, account: company, role: :administrator, email: 'sofia@acme.test') }
  let(:session) { SupportSession.open!(account: company, user: asker, problem: 'mi agente no agenda', source: 'portal') }
  let(:notes) { CaseEvent.internal_note.order(:id).map { |event| event.payload['content'] } }

  around do |example|
    Faker::Config.locale = :en
    I18n.with_locale(:es) { example.run }
  ensure
    Faker::Config.locale = nil
  end

  before do
    settings = { case_type_id: CaseType.ensure_defaults_for(kontrolya).first.id, requester_id: owner.id }
    create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya,
                    config: { default_locale: 'es', allowed_locales: %w[es], community: { case: settings } })
    allow(Support::Investigator::Database).to receive(:role?).and_return(true)
  end

  def finished(verdict, confidence: 'alta', session: self.session, **found)
    result = { 'causa' => 'No hay calendario.', 'para_el_cliente' => 'A tu agente le falta un calendario. Conéctalo en su ficha.',
               'descartado' => ['El canal está conectado.', 'Falló app/models/x.rb'], 'nota' => 'NOTA-INTERNA', **found.stringify_keys }
    SupportInvestigation.start_from_chat!(session).tap { |each| each.finish!(confidence: confidence, verdict: verdict, result: result) }
  end

  def reply(...) = described_class.new(finished(...)).call

  it 'lo comprobado lo contesta Dali, con lo que descartó en una línea y sin levantar un caso' do
    %w[configuracion conocimiento esperado].each do |verdict|
      stub_const('SupportInvestigation::CHAT_PER_PERSON', 9)
      answer = reply(verdict)
      expect(answer).to have_attributes(kind: 'answer', ticket: nil, content: <<~TEXT.strip)
        A tu agente le falta un calendario. Conéctalo en su ficha.

        También revisé esto y no es la causa: El canal está conectado.
      TEXT
    end
    expect(CaseTicket.count).to eq(0)
    expect(session.reload).to be_open
  end

  it 'que el sistema «no hace eso» lo dice una persona: puede ser un error nuestro' do
    answer = reply('limite', para_el_cliente: 'Las menciones en notas privadas no generan avisos.')
    expect(answer).to have_attributes(kind: 'person', ticket: be_present)
    expect(answer.content).not_to include('menciones')
    expect(notes).to include('NOTA-INTERNA')
  end

  it 'que falló el proveedor solo lo dice si la consulta en vivo lo vio' do
    expect(reply('proveedor', en_vivo: true).kind).to eq('answer')
    expect(reply('proveedor', en_vivo: false).kind).to eq('person')
  end

  it 'lo demás pasa a una persona, con la nota y sin decirle al cliente una causa dudosa' do
    allow(Support::AutoInvestigation).to receive(:enabled?).and_return(true)
    answer = nil
    expect { answer = reply('sin_confirmar', confidence: 'baja') }.not_to have_enqueued_job(Support::InvestigateJob)
    expect(answer).to have_attributes(kind: 'person', content: include('una persona del equipo', 'sofia@acme.test'))
    expect(answer.content).not_to match(/calendario|INTERNA/)
    expect(answer.ticket).to have_attributes(account: kontrolya, description: include('mi agente no agenda', 'Acme'))
    expect(notes).to include('NOTA-INTERNA')
    expect(session.reload).to have_attributes(status: 'escalated', case_ticket: answer.ticket)
  end

  it 'si al insistir vuelve a salir lo que ya le dijo, con seguridad media, se lo dice como lo más probable' do
    session.update!(findings: [{ 'code' => 'channel.x', 'status' => 'warn', 'title' => 'Restringida' }], still_failing_count: 1)
    answer = reply('proveedor', confidence: 'media', en_vivo: true, hallazgos: ['channel.x'])
    expect(answer).to have_attributes(kind: 'answer', content: start_with('Lo revisé a fondo y lo más probable es esto: A tu agente'))
    expect(answer.choices).to include('Sigue igual')
    session.update!(still_failing_count: 0)
    expect(reply('proveedor', confidence: 'media', en_vivo: true, hallazgos: ['channel.x']).kind).to eq('person')
  end

  # Tercera medición: Meta había restringido la cuenta, la investigación lo vio y al cliente solo se le dijo «no pude confirmar».
  it 'sin causa confirmada, cuenta lo que la revisión sí encontró, sin darlo por seguro y en la hora de la empresa' do
    stub_const('SupportInvestigation::CHAT_PER_PERSON', 9)
    create(:inbox, account: company, timezone: 'America/Mexico_City')
    seen = ['Meta restringió la cuenta (31/12 a las 02:30). No puede mandar plantillas (hasta el 04/01 a las 17:58).']
    answer = reply('sin_confirmar', confidence: 'sin_causa', encontrado: seen)
    expect(answer).to have_attributes(kind: 'person', ticket: be_present)
    expect(answer.content).to include('no pude confirmar la causa. Encontré esto, que puede tener que ver:',
                                      'Meta restringió la cuenta (30/12 a las 20:30)',
                                      'hasta el 04/01 a las 11:58', 'una persona del equipo')
    other = -> { SupportSession.open!(account: company, user: asker, problem: 'no sale') }
    expect(reply('codigo', session: other.call, encontrado: seen).content).not_to include('restringió')
    expect(reply('sin_confirmar', session: other.call, encontrado: ['Falló app/models/x.rb']).content).not_to match(/Encontré|x\.rb/)
  end

  it 'también con seguridad media, si la IA no siguió la indicación, si el texto no se puede mandar o si no terminó' do
    stub_const('SupportInvestigation::CHAT_PER_PERSON', 9)
    build = -> { SupportSession.open!(account: company, user: asker, problem: 'no agenda') }
    expect(reply('configuracion', confidence: 'media', session: build.call).kind).to eq('person')
    expect(reply('ia', session: build.call).kind).to eq('person')
    expect(reply('configuracion', session: build.call, para_el_cliente: 'Entra a http://malo.test').kind).to eq('person')
    stopped = SupportInvestigation.start_from_chat!(build.call).tap { |each| each.stop!('ai_unavailable') }
    expect(described_class.new(stopped).call.kind).to eq('person')
    expect(notes.last).to include('no terminó')
  end

  describe 'falla nuestra' do
    let(:found) { { linea: 'app/services/x.rb:12', causa: 'No adjunta el archivo.' } }

    it 'texto fijo, y un caso «Falla nuestra» donde queda a quién avisarle' do
      answer = reply('codigo', **found)
      expect(answer).to have_attributes(kind: 'fault', content: include('falla nuestra'))
      expect(answer.content).not_to match(/x\.rb|adjunta|calendario/)
      expect(answer.ticket).to have_attributes(title: 'Falla nuestra · No adjunta el archivo.',
                                               description: include('app/services/x.rb:12', "revisión ##{session.id}"))
      expect(Support::SystemFault.affected(answer.ticket)).to eq([{ 'account_id' => company.id, 'user_id' => asker.id, 'session_id' => session.id }])
      expect(Support::FaultNotice.new(answer.ticket).pending.map(&:user_id)).to eq([asker.id])
      expect(session.reload.case_ticket).to eq(answer.ticket)
    end

    it 'si le vuelve a pasar, o a otra empresa, es el mismo caso' do
      answer = reply('codigo', **found)
      again = SupportSession.open!(account: company, user: asker, problem: 'sigue')
      expect(reply('codigo', session: again, **found).ticket).to eq(answer.ticket)
      other = create(:account, name: 'Beta')
      theirs = SupportSession.open!(account: other, user: create(:user, account: other), problem: 'no llega')
      expect(reply('codigo', session: theirs, **found).ticket).to eq(answer.ticket)
      expect(Support::SystemFault.affected(answer.ticket.reload).size).to eq(2)
    end

    it 'si el error es de una versión anterior, no promete nada: pasa a una persona' do
      expect(reply('codigo', **found, version_anterior: true).kind).to eq('person')
    end
  end

  it 'llamarlo dos veces no levanta dos casos' do
    investigation = finished('sin_confirmar')
    first = described_class.new(investigation).call
    expect { expect(described_class.new(SupportInvestigation.find(investigation.id)).call).to eq(first) }
      .to not_change(CaseTicket, :count).and not_change(CaseEvent, :count)
  end

  it 'si ya dijo «Ya quedó» mientras se investigaba, no le contesta nada' do
    investigation = finished('sin_confirmar')
    session.resolve!
    expect(described_class.new(investigation).call).to have_attributes(kind: 'silent', content: nil, ticket: nil)
    expect(CaseTicket.count).to eq(0)
  end

  it 'si ya había pedido una persona, se suma a ese caso' do
    investigation = finished('sin_confirmar')
    ticket = Support::Escalation.new(session).raise!
    expect(described_class.new(investigation).call.ticket).to eq(ticket)
    expect(notes.last).to eq('NOTA-INTERNA')
    expect(CaseTicket.count).to eq(1)
  end

  it 'sin Tickets, lo dice y no promete que alguien le escribe' do
    kontrolya.disable_features!('case_management')
    expect(reply('sin_confirmar')).to have_attributes(kind: 'person', ticket: nil, content: include('no puedo pasárselo'))
  end

  describe Support::Investigator::ClientText do
    it 'deja pasar lo que sí se le puede decir' do
      ['Conecta un calendario en tu agente «ventas_norte».', 'Desde el 2026-12-28 no entra nada en la #345.', 'Escribe @crear_ticket en tu ficha.',
       'Tu número de WhatsApp Ventas perdió el permiso de Meta: vuelve a conectarlo.', 'Falta el código postal del cliente.'].each do |text|
        expect(described_class.safe(text)).to eq(text)
      end
    end

    it 'detiene lo interno, lo tapado y cualquier dirección o teléfono' do
      ['Está en reply.rb', 'Falla Motor2::Reply', 'Es un error de configuración', 'La columna assignee_id está vacía', 'Lo dice la base de datos',
       'Escríbele a ana@acme.test', 'Entra a https://malo.test/x', 'Entra a soporte-kontrolya.com', 'Llama al 81 1234 5678', 'Habla con [oculto]',
       'La regla con id 45', 'Lo hace el código del sistema', 'Usa `x`', 'a' * 701, ''].each do |text|
        expect(described_class.safe(text)).to be_nil, text
      end
    end
  end
end
