# frozen_string_literal: true

require 'rails_helper'

# Agentes listos (2026-12-10): la bienvenida con {{contacto}} y {{agente}}, y la que trae un agente nuevo.
RSpec.describe Motor2::Welcome do
  let(:account) { create(:account, name: 'Grúas Norte') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }

  describe '.render' do
    let(:text) { '¡Hola {{contacto}}! 👋 Soy {{agente}} de Grúas Norte.' }

    it 'pone el primer nombre del cliente y el del agente' do
      contact = build(:contact, name: 'pedro ramírez')
      expect(described_class.render(text, contact: contact, agent_name: 'Eduart'))
        .to eq('¡Hola Pedro! 👋 Soy Eduart de Grúas Norte.')
    end

    it 'sin nombre de verdad (un teléfono o vacío) lo quita sin dejar huecos' do
      [build(:contact, name: '+52 81 1234 5678'), build(:contact, name: ''), nil].each do |contact|
        expect(described_class.render(text, contact: contact, agent_name: 'Eduart'))
          .to eq('¡Hola! 👋 Soy Eduart de Grúas Norte.')
      end
    end

    it 'con el nombre al inicio, no deja la coma suelta' do
      expect(described_class.render('{{contacto}}, gracias por escribir.', contact: nil)).to eq('gracias por escribir.')
    end

    it 'sin nombre del agente dice «el asistente»' do
      expect(described_class.render('Soy {{agente}}.', agent_name: '')).to eq('Soy el asistente.')
    end

    it 'un texto sin variables sale igual' do
      expect(described_class.render('¡Bienvenido!', contact: nil)).to eq('¡Bienvenido!')
    end
  end

  describe '.default_text' do
    it 'prospectos: con su empresa y lo que vende, sin pregunta al final' do
      AgentBase::BusinessData.update!(account, { 'fixed' => { 'what' => 'Renta de grúas y montacargas' } })
      text = described_class.default_text(account.reload, 'prospects')
      expect(text).to eq('¡Hola {{contacto}}! 👋 Soy {{agente}} de Grúas Norte. Con gusto te doy información sobre renta de grúas y montacargas.')
      expect(text).not_to end_with('?')
    end

    it 'clientes: de usted si la empresa habla formal' do
      AgentBase::CompanyVoice.update!(account, { 'tone' => 'formal' })
      expect(described_class.default_text(account.reload, 'customers'))
        .to eq('¡Hola {{contacto}}! 👋 Soy {{agente}} de Grúas Norte. Estoy para ayudarle. ¿En qué le puedo apoyar?')
    end

    it 'cobranza y vendedor de campaña no llevan (abren con plantilla)' do
      expect(described_class.default_text(account, 'collections')).to eq('')
      expect(described_class.default_text(account, 'campaign_seller')).to eq('')
    end
  end

  describe 'al crear un agente (Motor2::Functions::Form)' do
    def create_agent(settings)
      Motor2::Functions::Form.new(account, { kind: 'prospects', name: "Prospectos #{SecureRandom.hex(3)}", display_name: 'Eduart',
                                             inbox_ids: [inbox.id], settings: settings }, user: admin).save
    end

    it 'nace apagado si no se dice otra cosa' do
      expect(create_agent({}).attending).to be(false)
    end

    it 'sin bienvenida en la pantalla (Constructor, Dali) trae la de su negocio' do
      expect(create_agent({}).motor2['welcome']).to start_with('¡Hola {{contacto}}! 👋 Soy {{agente}} de Grúas Norte.')
    end

    it 'respeta la que manda la pantalla, aunque la haya borrado' do
      expect(create_agent({ 'welcome' => '' }).motor2['welcome']).to eq('')
      expect(create_agent({ 'welcome' => 'Hola, soy {{agente}}.' }).motor2['welcome']).to eq('Hola, soy {{agente}}.')
    end

    it 'a un agente que ya existe no le pone bienvenida al guardarlo' do
      agent = create_agent({ 'welcome' => '' })
      Motor2::Functions::Form.new(account, { settings: { 'objective' => 'handoff' } }, user: admin, template: agent).save
      expect(agent.reload.motor2['welcome']).to eq('')
    end
  end
end
