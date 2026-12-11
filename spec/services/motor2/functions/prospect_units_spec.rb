# frozen_string_literal: true

require 'rails_helper'

# Plan-Venta-Unidades U2 — lo general de «Atención a prospectos»: cuántas opciones, si da el precio y las fotos en
# Recomendar (sin contestar, como siempre) y el archivo «cuando se hable de…». OpenAI no se llama.
RSpec.describe Motor2::Functions::ProspectUnits do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:contact) { create(:contact, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:agent) do
    Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Prospectos', enabled: true, inbox_ids: [inbox.id],
                                           settings: { 'price_source' => 'catalog' } }, user: admin).save
  end

  def turn_with(answers = {})
    agent.update!(motor2: agent.motor2.deep_merge('answers' => answers)) if answers.any?
    Motor2::Runner.new(Motor2::Config.new(agent.reload), state: Motor2::State.new, conversation: conversation).tap do |turn|
      turn.instance_variable_set(:@skills, Motor2::Skills.for(turn))
    end
  end

  def recommend(turn) = turn.send(:tool, 'recomendar', { 'lo_que_busca' => 'llanta' })

  before do
    ['Llanta chica', 'Llanta mediana', 'Llanta grande'].each_with_index do |name, i|
      item = account.catalog_items.create!(name: name, kind: :product, price: 100 * (i + 1), active: true)
      item.image.attach(fixture_file_upload(Rails.root.join('spec/assets/sample.png'), 'image/png'))
    end
  end

  it 'sin contestar nada, Recomendar queda como siempre: 3, con precio y foto' do
    turn = turn_with
    expect(recommend(turn)[:opciones].size).to eq(3)
    expect(recommend(turn_with)[:opciones].first).to include(:precio)
    expect(turn.attachments.size).to eq(3)
    expect(Motor2::Skills.for(turn).find { |s| s.key == 'recommend' }.instructions).to include('2 o 3 opciones', 'nombre y el precio de cada una')
  end

  it 'con 2 a la vez, «el precio lo da un asesor» y fotos solo si las pide' do
    turn = turn_with('offer_count' => '2', 'price_mode' => 'advisor', 'photos_mode' => 'ask')
    options = recommend(turn)[:opciones]
    expect(options.size).to eq(2)
    expect(options.first).not_to have_key(:precio)
    expect(turn.attachments).to be_empty
    expect(Motor2::Config.new(agent.reload).function.prompt).to include('un asesor se lo da')
  end

  it 'archivo «cuando se hable de…»: con la palabra en el mensaje del cliente va una vez' do
    create(:ai_agent_attachment, tracking_template: agent, account: account, name: 'caja',
                                 file: fixture_file_upload(Rails.root.join('spec/assets/sample.png'), 'image/png'))
    agent.update!(resources: agent.resources.to_h.merge('files' => { 'caja' => { 'topics' => 'financiamiento, crédito' } }))
    turn = turn_with
    turn.send(:turn_history) # prepara las habilidades con la plática
    expect(turn.attachments).to be_empty

    allow(Motor2::Prompt).to receive(:history).and_return([{ role: 'user', content: '¿Tienen crédito?' }])
    turn = turn_with
    turn.send(:turn_history)
    expect(turn.attachments.pluck(:name)).to eq(['caja'])
  end
end
