# frozen_string_literal: true

require 'rails_helper'

# Base común: «Cómo habla tu empresa» y la nota del contacto, en Seguimiento IA y Agentes listos.
RSpec.describe AgentBase::CompanyVoice do
  let(:account) { create(:account) }

  it 'guarda solo lo que tiene texto y arma el bloque' do
    described_class.update!(account, { 'tone' => 'formal', 'style' => ' Sin emojis ', 'never' => 'No ofrecer descuentos', 'who' => '' })

    expect(described_class.get(account)).to include('tone' => 'formal', 'style' => 'Sin emojis', 'who' => '')
    block = described_class.block(account)
    expect(block).to include('CÓMO HABLA LA EMPRESA', '- Tono: formal y respetuoso, de usted', '- Detalle del estilo: Sin emojis',
                             '- Nunca: No ofrecer descuentos')
    expect(block).not_to include('Quiénes somos')
  end

  it 'el tono de antes (texto libre) pasa a una opción y el texto al detalle del estilo' do
    account.update!(custom_attributes: { 'ai_voice' => { 'tone' => 'Amable, siempre de usted' } })
    expect(described_class.get(account)).to include('tone' => 'formal', 'style' => 'Amable, siempre de usted')

    account.update!(custom_attributes: { 'ai_voice' => { 'tone' => 'directo', 'style' => 'Corto' } })
    expect(described_class.get(account)).to include('tone' => 'directo', 'style' => 'Corto')

    expect(described_class.clean({ 'tone' => 'De tú, muy relajado' })).to eq('tone' => 'cercano', 'style' => 'De tú, muy relajado')
    expect(described_class.tone_form('formal')).to eq('usted')
    expect(described_class.tone_form('')).to eq('tu')
  end

  it 'sin nada guardado no agrega nada' do
    expect(described_class.block(account)).to eq('')
  end

  it 'el Seguimiento IA y el agente de prospectos lo toman, con la nota del contacto' do
    described_class.update!(account, { 'roles' => 'Distribuidores: son socios' })
    user = create(:user, account: account, role: :administrator)
    inbox = create(:inbox, account: account)
    contact = create(:contact, account: account)
    create(:note, account: account, user: user, contact: contact, content: 'Viene recomendado por Juan', is_for_ia: true)
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    follow_up = AiFollowUp.create!(account: account, conversation: conversation, contact: contact, objective: 'Saber cómo va',
                                   created_by: user)
    agent = Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Sofi', inbox_ids: [inbox.id], settings: {} }, user: user).save
    runner = Motor2::Runner.new(Motor2::Config.new(agent), state: Motor2::State.new, conversation: conversation)

    prompts = [AiFollowUps::Prompt.new(follow_up).system, Motor2::Prompt.new(runner, Motor2::Skills.for(runner)).system]
    expect(prompts).to all(include('Distribuidores: son socios', 'Viene recomendado por Juan'))
  end
end
