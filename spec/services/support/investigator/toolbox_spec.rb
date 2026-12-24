require 'rails_helper'

RSpec.describe Support::Investigator::Toolbox do
  let(:kontrolya) { create(:account) }
  let(:company) { create(:account) }
  let(:ticket) { case_of(kontrolya) }
  let(:investigation) { SupportInvestigation.start!(case_ticket: ticket) }
  let(:toolbox) { described_class.new(investigation) }

  def case_of(account) = CaseTicket.create!(account: account, title: 'No salen', contact: create(:contact, account: account))

  before do
    create(:portal, account: kontrolya, slug: Assistant::GuidePublisher.portal_slug)
    Support::Investigator::Database.setup!
    SupportSession.open!(account: company, problem: 'no salen').update!(case_ticket: ticket)
  end

  def ask(name, args = {}) = JSON.parse(toolbox.call(name, args))

  it 'investiga a la empresa que levantó el caso, aunque el modelo pida otra' do
    create(:label, account: company, title: 'suya')
    create(:label, account: kontrolya, title: 'ajena')
    rows = ask('read_rows', 'table' => 'labels', 'columns' => ['title'], 'account_id' => kontrolya.id, 'account' => kontrolya.id)
    expect(rows).to eq('renglones' => [{ 'title' => 'suya' }])
    expect(ask('count_rows', 'table' => 'labels')['total'].first['total']).to eq(1)
  end

  it 'tapa los datos personales de los mensajes' do
    create(:message, account: company, conversation: create(:conversation, account: company), content: 'soy ana@example.com, 81 1234 5678')
    expect(ask('read_rows', 'table' => 'messages', 'columns' => ['content'])['renglones'].first['content']).to eq('soy [correo], [número]')
  end

  it 'explica las tablas y no ofrece nada que escriba' do
    expect(ask('list_tables').keys).to include('messages', 'conversations')
    expect(ask('list_tables', 'table' => 'messages')['estados']['status']).to include('failed')
    expect(described_class.definitions.map { |tool| tool.dig(:function, :name) }).to eq(described_class::TOOLS.keys)
  end

  it 'lo negado y lo que falla queda en la bitácora, sin lo que se leyó' do
    expect(ask('read_rows', 'table' => 'access_tokens')['error']).to include('no está permitida')
    expect(ask('borrar_todo')['error']).to include('no existe')
    expect(ask('read_code', 'path' => '.env')['error']).to include('no')
    expect(ask('read_rows')['error']).to include('ArgumentError')
    ask('read_rows', 'table' => 'contacts', 'where' => [{ 'column' => 'owner_id', 'op' => 'eq', 'value' => 'ana@example.com' }])
    steps = investigation.steps.order(:id)
    expect(steps.pluck(:status)).to eq(%w[denied denied denied error denied])
    expect(steps.last.params.to_json).to include('[correo]')
    expect { steps.first.update!(tool: 'x') }.to raise_error(ActiveRecord::ReadOnlyRecord)
  end

  it 'recorta una respuesta enorme' do
    stub_const("#{described_class}::OUTPUT_MAX", 100)
    expect(ask('list_tables')).to include('recortado')
  end

  describe 'topes' do
    it 'se detiene al acabarse los pasos o el gasto, o si ya terminó' do
      stub_const('SupportInvestigation::STEPS_MAX', 1)
      ask('list_tables')
      expect { ask('list_tables') }.to raise_error(Support::Investigator::LimitReached, /pasos/)
      stub_const('SupportInvestigation::STEPS_MAX', 9)
      investigation.add_cost!(SupportInvestigation::COST_MAX)
      expect { ask('list_tables') }.to raise_error(Support::Investigator::LimitReached, /gasto/)
      investigation.finish!
      expect { ask('list_tables') }.to raise_error(Support::Investigator::LimitReached, /terminó/)
    end

    it 'no empieza otra si hoy ya se gastó lo permitido' do
      investigation.add_cost!(SupportInvestigation::DAILY_COST_MAX)
      expect { SupportInvestigation.start!(case_ticket: ticket) }.to raise_error(Support::Investigator::LimitReached)
    end
  end

  it 'solo casos de soporte que digan de qué empresa son' do
    expect do
      SupportInvestigation.start!(case_ticket: case_of(company))
    end.to raise_error(Support::Investigator::Denied, /Kontrolya/)
    expect do
      SupportInvestigation.start!(case_ticket: case_of(kontrolya))
    end.to raise_error(Support::Investigator::Denied, /empresa/)
  end
end
