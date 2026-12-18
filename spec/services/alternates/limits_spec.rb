# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Alternates::Limits do
  let(:principal) { create(:account) }
  let(:admin) { create(:user, account: principal, role: :administrator) }
  let(:alternate) { Alternates::Manager.new(principal, admin).create!(name: 'Demo') }

  before { stub_const('Alternates::CONTACT_LIMIT', 3) }

  describe 'contactos' do
    it 'no deja crear más del tope, pero el que llega por un mensaje sí entra' do
      3.times { |i| create(:contact, account: alternate, name: "C#{i}") }

      extra = alternate.contacts.new(name: 'Uno más')
      expect(extra).not_to be_valid
      expect(extra.errors.full_messages.join).to include(I18n.t('alternates.errors.contacts', limit: 3))

      described_class.inbound { alternate.contacts.create!(name: 'Escribió por WhatsApp') }
      expect(alternate.contacts.count).to eq(4)
      expect(Alternates.contacts_full?(alternate)).to be(true)
    end

    it 'en la principal no hay tope' do
      4.times { |i| create(:contact, account: principal, name: "C#{i}") }

      expect(principal.contacts.count).to eq(4)
    end
  end

  describe 'bandejas' do
    it 'hasta 2, sin contar la principal' do
      create(:inbox, account: alternate)
      expect(described_class.inboxes_full?(alternate)).to be(false)

      create(:inbox, account: alternate)
      expect(described_class.inboxes_full?(alternate)).to be(true)
      expect(described_class.inboxes_full?(principal)).to be(false)
    end
  end

  describe 'IA' do
    before do
      create(:integrations_hook, account: principal, app_id: 'openai', settings: { 'api_key' => 'sk-principal' })
      stub_const('Alternates::AI_DAILY', 2)
      stub_const('Alternates::DALI_DAILY', 1)
    end

    it 'usa la llave de la principal con su propio tope del día' do
      expect(Kontrolya::AiTrial.key_for(alternate)).to eq('sk-principal')
      expect(Kontrolya::AiTrial.key_for(alternate, count: false)).to eq('sk-principal')
      expect(Kontrolya::AiTrial.key_for(alternate)).to eq('sk-principal')
      expect(Kontrolya::AiTrial.key_for(alternate)).to be_nil
      expect(Kontrolya::AiTrial.available?(alternate)).to be(false)
      expect(Kontrolya::AiTrial.key_for(principal)).to eq('sk-principal')
    end

    it 'Dali tiene su propio tope y no gasta el de los agentes' do
      Alternates.count_ai!(alternate, :dali)

      described_class.dali { expect(Kontrolya::AiTrial.available?(alternate)).to be(false) }
      expect(Kontrolya::AiTrial.available?(alternate)).to be(true)
    end

    it 'no ofrece IA de cortesía propia' do
      expect(Kontrolya::AiCourtesy.offer?(alternate)).to be(false)
    end
  end

  describe 'envíos de campaña' do
    it 'manda hasta 20 al día en toda la cuenta y luego espera a mañana' do
      stub_const('Alternates::DAILY_SENDS', 1)
      campaign = create(:tracking_campaign, account: alternate)
      sent = create(:contact_tracking, account: alternate, tracking_campaign: campaign, last_attempt_at: Time.current)
      waiting = create(:contact_tracking, account: alternate, tracking_campaign: campaign)

      expect(described_class.sends_wait_until(waiting)).to be > Time.current
      expect(described_class.sends_wait_until(sent)).to be_nil
    end
  end
end
