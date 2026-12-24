require 'rails_helper'

# docs/soporte_eficiente_plan.md, memoria larga: los últimos mensajes tal cual y un resumen de lo anterior, sin huecos.
RSpec.describe PortalCommunity::ChatSummary do
  let(:kontrolya) { create(:account) }
  let(:portal) { create(:portal, slug: Assistant::GuidePublisher.portal_slug, account: kontrolya, config: { allowed_locales: %w[es] }) }
  let(:acme) { create(:account, name: 'Acme') }
  let(:beta) { create(:account, name: 'Beta') }
  let(:chat) { portal.portal_chats.create!(visitor_key: 'u1', support_account_id: acme.id) }
  let(:service) { described_class.new(chat) }
  let(:asked) { [] }

  before do
    allow(service).to receive(:chat) do |**args|
      asked << args
      "- Resumen #{asked.size}"
    end
  end

  def talk(count, account: acme, from: 1)
    (from...(from + count)).each do |n|
      chat.messages.create!(role: n.odd? ? 'user' : 'assistant', content: "mensaje #{n}.", support_account_id: account.id)
    end
    chat.messages.reset
  end

  def context = described_class.context(chat, chat.current_history(chat.messages.reload.to_a))

  it 'una plática corta va completa y no se resume' do
    talk(29)
    expect(described_class.due?(chat)).to be(false)
    service.refresh!
    expect(asked).to be_empty
    expect(context.first).to be_nil
    expect(context.last.size).to eq(29)
  end

  it 'a los 30 resume los 10 primeros y siguen 20 tal cual; el siguiente resumen integra el anterior' do
    talk(30)
    expect(described_class.due?(chat)).to be(true)
    service.refresh!
    expect(asked.last[:user]).to include('mensaje 1.', 'mensaje 10.').and(satisfy { |text| text.exclude?('mensaje 11.') })
    expect(context.first).to eq('- Resumen 1')
    expect(context.last.map(&:content)).to eq((11..30).map { |n| "mensaje #{n}." })

    talk(10, from: 31)
    service.refresh!
    expect(asked.last[:user]).to include('- Resumen 1', 'mensaje 11.', 'mensaje 20.')
    expect(context.last.first.content).to eq('mensaje 21.')
  end

  it 'solo encola el resumen cuando ya toca' do
    talk(29)
    expect { described_class.enqueue(chat) }.not_to have_enqueued_job(PortalCommunity::ChatSummaryJob)
    talk(1, from: 30)
    expect { described_class.enqueue(chat) }.to have_enqueued_job(PortalCommunity::ChatSummaryJob).with(chat.id)
  end

  it 'si OpenAI falla, se queda como estaba y los mensajes van completos' do
    talk(32)
    allow(service).to receive(:chat).and_return(nil)
    service.refresh!
    expect(context.first).to be_nil
    expect(context.last.size).to eq(32)
  end

  it 'al cambiar de empresa el resumen de la otra no se usa' do
    talk(30)
    service.refresh!
    chat.update!(support_account_id: beta.id)
    talk(2, account: beta, from: 31)
    expect(context.first).to be_nil
    expect(context.last.map(&:content)).to eq(['mensaje 31.', 'mensaje 32.'])
  end
end
