# frozen_string_literal: true

require 'rails_helper'

# 2026-12-16: pasadas las 24 h, las variables que ya trae quien manda (las que eligió la empresa) van tal cual y la
# IA llena solo las que faltan.
RSpec.describe Motor2::LateMessage do
  let(:account) { create(:account) }
  let(:inbox) { create(:channel_whatsapp, account: account, sync_templates: false, validate_provider_config: false).inbox }
  let(:contact) { create(:contact, account: account, name: 'Mario López') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:tracking) { instance_double(ContactTracking, conversation: conversation, account: account, contact: contact, tracking_campaign: nil) }
  let(:template) { { name: 'aviso_evento', language: 'es_MX', body: 'Hola {{1}}, {{2}} en {{3}}', variables: %w[1 2 3] } }
  let(:templates) { instance_double(AiFollowUps::Templates, find: template) }
  let(:filler) { instance_double(Motor2::TemplateFiller) }

  before do
    allow(described_class).to receive(:window_open?).and_return(false)
    allow(AiFollowUps::Templates).to receive(:new).and_return(templates)
    allow(templates).to receive(:fill).and_return(error: 'no se manda en la prueba')
    allow(Motor2::TemplateFiller).to receive(:new).and_return(filler)
  end

  it 'la IA llena solo las variables que faltan' do
    allow(filler).to receive(:call).and_return('2' => 'mañana es el evento')
    described_class.deliver(tracking, 'Mañana es el evento', template: 'aviso_evento', values: { '1' => 'Mario', '3' => 'Hotel Fiesta' })

    expect(filler).to have_received(:call).with(hash_including(variables: %w[2]))
    expect(templates).to have_received(:fill).with('aviso_evento', 'es_MX', { '2' => 'mañana es el evento', '1' => 'Mario', '3' => 'Hotel Fiesta' })
  end

  it 'si ya vienen todas, no se le pregunta a la IA' do
    allow(filler).to receive(:call)
    described_class.deliver(tracking, 'x', template: 'aviso_evento', values: { '1' => 'Mario', '2' => 'mañana', '3' => 'Hotel', '9' => 'sobra' })

    expect(filler).not_to have_received(:call)
    expect(templates).to have_received(:fill).with('aviso_evento', 'es_MX', { '1' => 'Mario', '2' => 'mañana', '3' => 'Hotel' })
  end

  it 'sin variables elegidas, todas las llena la IA como antes' do
    allow(filler).to receive(:call).and_return({})
    described_class.deliver(tracking, 'x', template: 'aviso_evento')

    expect(filler).to have_received(:call).with(hash_including(variables: %w[1 2 3]))
  end
end
