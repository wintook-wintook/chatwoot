require 'rails_helper'

# F7: el recorrido completo con un modelo imitado (sin OpenAI).
RSpec.describe Support::Investigator::Run do
  let(:kontrolya) { create(:account) }
  let(:company) { create(:account) }
  let(:ticket) { CaseTicket.create!(account: kontrolya, title: 'No salen', contact: create(:contact, account: kontrolya)) }
  let(:investigation) { SupportInvestigation.start!(case_ticket: ticket) }
  let(:label) { create(:label, account: company, title: 'suya') }
  let(:model) { instance_double(Support::Investigator::Model) }
  let(:asked) { [] }

  before do
    create(:portal, account: kontrolya, slug: Assistant::GuidePublisher.portal_slug, config: { allowed_locales: %w[es], default_locale: 'es' })
    Support::Investigator::Database.setup!
    SupportSession.open!(account: company, problem: 'no salen, soy ana@example.com').update!(case_ticket: ticket)
  end

  def reply(*items, cost: 0.01) = Support::Investigator::Model::Reply.new(items: items, cost: cost)
  def tool(name, args) = { 'type' => 'function_call', 'call_id' => SecureRandom.hex(4), 'name' => name, 'arguments' => args.to_json }

  def conclusion(proofs, confidence: 'alta')
    result = { causa: 'La etiqueta está mal.', veredicto: 'conocimiento', seguridad: confidence, evidencia: proofs, descartado: ['El canal'],
               siguiente: 'dato', que_hacer: 'Corrígela.' }
    { 'type' => 'message', 'content' => [{ 'type' => 'output_text', 'text' => result.to_json }] }
  end

  def proof(table: nil, id: nil, file: nil) = { hallazgo: 'Lo dice', tabla: table, id: id, archivo: file, linea: (3 if file) }

  def answers(*replies)
    allow(model).to receive(:call) do |**args|
      asked << args.merge(input: args[:input].dup)
      replies.size > 1 ? replies.shift : replies.first
    end
    described_class.new(investigation, model: model).call
  end

  it 'lee, concluye y deja una nota interna con su evidencia' do
    note = answers(reply(tool('read_rows', { table: 'labels' })), reply(conclusion([proof(table: 'labels', id: label.id)])))
    content = note.payload['content']
    expect(note).to have_attributes(event_type: 'internal_note', actor: nil, case_ticket: ticket)
    expect(content).to include('Causa probable** · seguridad alta', 'La etiqueta está mal.', 'corregir un dato', "(tabla labels, id #{label.id})",
                               'El canal')
    expect(investigation.reload).to have_attributes(status: 'finished', confidence: 'alta', verdict: 'conocimiento', steps_count: 1, cost_usd: 0.02)
    expect(asked.first[:input].first[:content]).to include('no salen, soy [correo]')
    expect(asked.last[:input].last).to include(type: 'function_call_output', output: include('suya'))
  end

  it 'quita la evidencia que no se leyó y baja la seguridad' do
    note = answers(reply(conclusion([proof(table: 'labels', id: 999), proof(file: 'app/models/inventado.rb')])))
    expect(note.payload['content']).to include('seguridad baja')
    expect(note.payload['content']).not_to match(/999|inventado/)
    expect(investigation.reload.confidence).to eq('baja')
  end

  it 'al acabarse los pasos o el gasto concluye con lo que tiene' do
    stub_const('SupportInvestigation::STEPS_MAX', 1)
    answers(reply(tool('list_tables', {}), tool('list_tables', {})), reply(conclusion([], confidence: 'sin_causa')))
    expect(asked.pluck(:last)).to eq([false, true])
    expect(asked.last[:input].last[:output]).to include('Concluye')

    asked.clear
    again = SupportInvestigation.start!(case_ticket: ticket)
    allow(model).to receive(:call) { |**args| (asked << args[:last]) && (args[:last] ? reply(conclusion([])) : reply(tool('x', {}), cost: 0.45)) }
    described_class.new(again, model: model).call
    expect(asked).to eq([false, true])
  end

  it 'deja el borrador para el cliente; lo del código llega a desarrollo, con lo automático prendido o no' do
    allow(Support::CodeFault).to receive(:new).and_return(instance_double(Support::CodeFault, report!: nil))
    said = conclusion([proof(table: 'labels', id: label.id), proof(file: 'app/models/label.rb')])
    data = JSON.parse(said['content'][0]['text']).merge('veredicto' => 'codigo', 'para_el_cliente' => 'Está en label.rb')
    said['content'][0]['text'] = data.to_json
    read = reply(tool('read_rows', { table: 'labels' }), tool('read_code', { path: 'app/models/label.rb' }))
    [false, true].each do |on|
      allow(Support::AutoInvestigation).to receive(:enabled?).and_return(on)
      again = described_class.new(SupportInvestigation.start!(case_ticket: ticket), model: model)
      replies = [read, reply(said)]
      allow(model).to receive(:call) { replies.shift }
      expect(again.call.payload['content']).to include('Borrador para el cliente', 'Encontramos una falla nuestra')
      expect(Support::CodeFault).to have_received(:new).with(anything, line: 'app/models/label.rb:3', cause: be_present, error: nil)
                                                       .exactly(on ? 2 : 1).times
    end
  end

  it 'la línea que falla: la señalada si la leyó, no la primera que citó; la del error guardado gana' do
    toolbox = Support::Investigator::Toolbox.new(investigation)
    toolbox.lines_read.merge([['app/a.rb', 1], ['app/b.rb', 2], ['app/c.rb', 3]])
    toolbox.files_read.merge(%w[app/a.rb app/b.rb app/c.rb])
    error = SupportInternalError.new(id: 7, frames: ['app/d.rb:9 call'])
    allow(SupportInternalError).to receive(:where).and_return(SupportInternalError.none)
    cited = [proof(file: 'app/a.rb').merge(linea: 1), proof(file: 'app/c.rb')].map(&:stringify_keys)
    line = lambda do |place|
      Support::Investigator::Note.new({ 'veredicto' => 'codigo', 'evidencia' => cited, 'linea_que_falla' => place }, toolbox).code_line
    end
    expect(line.call({ 'archivo' => 'app/b.rb', 'linea' => 2 })).to eq('app/b.rb:2')
    expect(line.call({ 'archivo' => 'app/b.rb', 'linea' => 99 })).to eq('app/c.rb:3')
    expect(line.call(nil)).to eq('app/c.rb:3')
    allow(SupportInternalError).to receive(:where).and_return(instance_double(ActiveRecord::Relation, order: [error]))
    expect(line.call({ 'archivo' => 'app/b.rb', 'linea' => 2 })).to eq('app/d.rb:9')
  end

  describe Support::InvestigateJob do
    it 'si la IA no contesta, queda detenida con el motivo y sin nota' do
      allow(Support::Investigator::Model).to receive(:new).and_return(model)
      allow(model).to receive(:call).and_raise(Support::Investigator::Model::Unavailable, 'HTTP 500')
      expect { described_class.perform_now(investigation) }.not_to change(CaseEvent.internal_note, :count)
      expect(investigation.reload).to have_attributes(status: 'stopped', stop_reason: 'ai_unavailable')
    end
  end

  it 'no empieza otra mientras hay una en curso, salvo que se haya quedado trabada' do
    expect(SupportInvestigation.start!(case_ticket: ticket)).to eq(investigation)
    investigation.update!(created_at: 1.hour.ago)
    expect(SupportInvestigation.start!(case_ticket: ticket)).not_to eq(investigation)
  end
end
