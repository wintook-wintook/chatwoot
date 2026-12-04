require 'rails_helper'

RSpec.describe ContactTrackings::AdvisorHandoff do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:prompt) { "@ruta(asesor #humano: pásame con un encargado): - -> @pasar_asesor\n\n[ROL]\nGrúas." }
  let(:tracking) { create(:contact_tracking, account: account, inbox: inbox, conversation: conversation, complementary_prompt: prompt) }
  let(:mensaje) { create(:message, account: account, inbox: inbox, conversation: conversation, content: 'Pásame con un encargado') }

  def pasar(prompt_extra = '')
    tracking.update!(complementary_prompt: "#{prompt}#{prompt_extra}")
    described_class.new(tracking: tracking, message: mensaje, bot_user: admin).call
  end

  it 'contesta, deja nota con lo que pidió y avisa al administrador' do
    admin
    expect(pasar).to eq(described_class::DEFAULT_TEXT)
    nota = conversation.messages.where(private: true).last
    expect(nota.content).to include('pidió hablar con un asesor').and include('Pásame con un encargado')
    expect(described_class.pending?(conversation.reload)).to be(true)
    expect(conversation.assignee).to eq(admin)
  end

  it 'si lo vuelve a pedir sin resolver, dice que ya se avisó y vuelve a avisar (04/12/2026)' do
    pasar
    expect(described_class.new(tracking: tracking, message: mensaje, bot_user: admin).call).to eq(described_class::AGAIN_TEXT)
    expect(conversation.messages.where(private: true).last.content).to include('insiste en hablar con un asesor')
  end

  it 'el texto de la sección [ASESOR], si la hay' do
    expect(pasar("\n\n[ASESOR]\nYa te paso con Comercial; te escribe por aquí.\n")).to eq('Ya te paso con Comercial; te escribe por aquí.')
  end

  it 'al resolver la conversación, el pedido queda atendido' do
    pasar
    travel 1.minute do
      ReportingEvent.create!(account: account, conversation: conversation, inbox: inbox, name: 'conversation_resolved', value: 1)
      expect(described_class.pending?(conversation.reload)).to be(false)
    end
  end

  it 'solo los agentes que escriben @pasar_asesor' do
    expect(described_class.in_prompt?(tracking)).to be(true)
    expect(described_class.in_prompt?(instance_double(ContactTracking, complementary_prompt: '[ROL] x'))).to be(false)
    expect(described_class.pending?(create(:conversation, account: account, inbox: inbox))).to be(false)
  end
end
