# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Kontrolya::AiHealth, type: :request do
  let(:account) { create(:account) }
  let(:quota) { { error: { code: 'insufficient_quota', type: 'insufficient_quota', message: 'You exceeded your quota' } }.to_json }

  def http_response(klass, code, body = '{}')
    klass.new('1.1', code.to_s, 'x').tap { |r| allow(r).to receive(:body).and_return(body) }
  end

  before do
    create(:user, account: account)
    Redis::Alfred.delete(described_class.key(account))
    allow(Kontrolya::AiTrial).to receive(:own_key).and_return('sk-propia')
    allow(ActionCableBroadcastJob).to receive(:perform_later)
  end

  after { Redis::Alfred.delete(described_class.key(account)) }

  it 'sin saldo prende el aviso una vez, pausa las llamadas y lo quita la siguiente que sale bien' do
    described_class.record(account, http_response(Net::HTTPTooManyRequests, 429, quota))
    described_class.record(account, http_response(Net::HTTPTooManyRequests, 429, quota))

    expect(described_class.current(account)['cause']).to eq('no_credits')
    expect(described_class.blocked?(account)).to be(true)
    expect(ActionCableBroadcastJob).to have_received(:perform_later).once

    travel 11.minutes do
      expect(described_class.blocked?(account)).to be(false)
      described_class.record(account, http_response(Net::HTTPOK, 200))
    end
    expect(described_class.current(account)).to be_nil
    expect(ActionCableBroadcastJob).to have_received(:perform_later).twice
  end

  it 'lo pasajero (saturado, caído) no prende nada' do
    described_class.record(account, http_response(Net::HTTPTooManyRequests, 429, { error: { code: 'rate_limit_exceeded' } }.to_json))
    described_class.record(account, http_response(Net::HTTPInternalServerError, 500, 'oops'))
    expect(described_class.current(account)).to be_nil
  end

  it 'llave mala: invalid_key con la suya, platform con la de Kontrolya' do
    described_class.record(account, http_response(Net::HTTPUnauthorized, 401, { error: { code: 'invalid_api_key' } }.to_json))
    expect(described_class.current(account)['cause']).to eq('invalid_key')

    allow(Kontrolya::AiTrial).to receive(:own_key).and_return(nil)
    expect(described_class.classify(account, 429, quota)).to eq('platform')
  end

  it 'sin llave guarda la causa (para Dali) pero en la pantalla no sale nada; se quita sola cuando ya hay IA' do
    allow(Kontrolya::AiTrial).to receive_messages(own_key: nil, status: { source: 'ended' }, available?: false)
    described_class.missing_key!(account)
    expect(described_class.current(account)['cause']).to eq('trial_ended')
    expect(described_class.payload(account)).to be_nil

    allow(Kontrolya::AiTrial).to receive(:available?).and_return(true)
    expect(described_class.payload(account)).to be_nil
    expect(described_class.current(account)).to be_nil
  end

  it 'conectar OpenAI no es obligatorio: sin conectar, tope del día o falla de Kontrolya no salen; sin saldo y llave mala sí' do
    allow(Kontrolya::AiTrial).to receive(:available?).and_return(false)
    %w[no_key daily_limit platform].each do |cause|
      described_class.failed!(account, cause)
      expect(described_class.payload(account)).to be_nil
    end
    %w[no_credits invalid_key].each do |cause|
      described_class.failed!(account, cause)
      expect(described_class.payload(account)).to include(cause: cause)
    end
  end

  it 'en la cuenta (accounts/show) va el aviso' do
    described_class.failed!(account, 'no_credits')
    admin = create(:user, account: account, role: :administrator)
    get "/api/v1/accounts/#{account.id}", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['ai_health']).to include('cause' => 'no_credits')
  end
end
