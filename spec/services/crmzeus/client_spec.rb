require 'rails_helper'

RSpec.describe Crmzeus::Client do
  let(:base_url) { 'http://crmzeus.test:3000/' }
  let(:test_url) { 'http://crmzeus.test:3000/apiCrm/externalAccess/accessToken/api/v1/test' }
  let(:client) { described_class.new(base_url: base_url, token: 'tok') }

  describe '#test_connection' do
    it 'manda el token en el header y regresa el TITULO cuando ERROR es 0' do
      stub = stub_request(:post, test_url).with(headers: { 'api_access_token' => 'tok' })
                                          .to_return(status: 200, body: { ERROR: '0', TITULO: 'Conexión establecida' }.to_json)

      expect(client.test_connection).to eq('Conexión establecida')
      expect(stub).to have_been_requested
    end

    it 'levanta el TITULO cuando ERROR es 1 (versión mínima)' do
      stub_request(:post, test_url).to_return(status: 200, body: { ERROR: '1', TITULO: 'Actualice la BD' }.to_json)

      expect { client.test_connection }.to raise_error(described_class::Error, 'Actualice la BD')
    end

    it 'levanta el mensaje de CRMZeus con token inválido ([{error, opc}])' do
      stub_request(:post, test_url).to_return(status: 404, body: [{ error: true, opc: 'El token proporcionado no es válido' }].to_json)

      expect { client.test_connection }.to raise_error(described_class::Error, 'El token proporcionado no es válido')
    end

    it 'levanta el mensaje con el formato {error, message}' do
      stub_request(:post, test_url).to_return(status: 401, body: { error: 'unauthorized', message: 'Token vencido' }.to_json)

      expect { client.test_connection }.to raise_error(described_class::Error, 'Token vencido')
    end

    it 'levanta el código cuando la respuesta no es JSON' do
      stub_request(:post, test_url).to_return(status: 500, body: 'TypeError: …')

      expect { client.test_connection }.to raise_error(described_class::Error, 'CRMZeus respondió 500')
    end

    it 'levanta un error legible si no responde' do
      stub_request(:post, test_url).to_timeout

      expect { client.test_connection }.to raise_error(described_class::Error, /no respondió a tiempo/)
    end

    it 'levanta un error legible si no hay conexión' do
      stub_request(:post, test_url).to_raise(Errno::ECONNREFUSED)

      expect { client.test_connection }.to raise_error(described_class::Error, /No se pudo conectar/)
    end
  end

  describe '#upsert_organization' do
    let(:upd_url) { 'http://crmzeus.test:3000/apiCrm/externalAccess/accessToken/api/v1/org/upd_Organizacion' }

    it 'manda el body y regresa el cliente con CLIENTE_ID' do
      stub = stub_request(:post, upd_url).with(body: { 'TIPO_ORG' => 1, 'NOMBRE_COMERCIAL' => 'Sol' }.to_json)
                                         .to_return(status: 200, body: { CLIENTE_ID: 55, NOMBRE_COMERCIAL: 'Sol' }.to_json)

      expect(client.upsert_organization('TIPO_ORG' => 1, 'NOMBRE_COMERCIAL' => 'Sol')['CLIENTE_ID']).to eq(55)
      expect(stub).to have_been_requested
    end

    it 'levanta el mensaje de validación de CRMZeus (500 con el texto)' do
      stub_request(:post, upd_url).to_return(status: 500, body: 'Ya está dado de alta otro cliente o prospecto con la misma Clave'.to_json)

      expect { client.upsert_organization({}) }.to raise_error(described_class::Error, /misma Clave/)
    end

    it 'muestra solo la primera línea de una traza' do
      stub_request(:post, upd_url).to_return(status: 500, body: "TypeError: x is undefined\n    at utils.js:10".to_json)

      expect { client.upsert_organization({}) }.to raise_error(described_class::Error, 'TypeError: x is undefined')
    end

    it 'levanta error si no regresa CLIENTE_ID' do
      stub_request(:post, upd_url).to_return(status: 200, body: {}.to_json)

      expect { client.upsert_organization({}) }.to raise_error(described_class::Error, /no regresó/)
    end
  end

  describe '#organization y #catalog' do
    it 'regresa el primer renglón de get_Organizacion' do
      stub_request(:post, 'http://crmzeus.test:3000/apiCrm/externalAccess/accessToken/api/v1/org/get_Organizacion')
        .with(body: { CLIENTE_ID: 55 }.to_json)
        .to_return(status: 200, body: [{ CLIENTE_ID: 55, CLAVE_CLIENTE_ID: 56, DIR_CLI_ID: 57 }].to_json)

      expect(client.organization('55')).to include('CLAVE_CLIENTE_ID' => 56, 'DIR_CLI_ID' => 57)
    end

    it 'regresa los renglones del catálogo con sus filtros' do
      stub_request(:post, 'http://crmzeus.test:3000/apiCrm/externalAccess/accessToken/api/v1/catalog/getLst_Ciudad')
        .with(body: { ESTADO_ID: 19 }.to_json)
        .to_return(status: 200, body: [{ CIUDAD_ID: 900, NOMBRE: 'MONTERREY' }].to_json)

      expect(client.catalog('getLst_Ciudad', { ESTADO_ID: 19 })).to eq([{ 'CIUDAD_ID' => 900, 'NOMBRE' => 'MONTERREY' }])
    end
  end

  it 'rechaza URL sin http(s)' do
    expect { described_class.new(base_url: 'ftp://x', token: 't').test_connection }.to raise_error(described_class::Error, /http/)
  end

  it 'exige URL y token' do
    expect { described_class.new(base_url: '', token: 't') }.to raise_error(described_class::Error)
  end

  describe '.for_account' do
    let(:account) { create(:account) }

    it 'usa el hook crmzeus activo de la cuenta' do
      settings = { api_url_base: 'http://crmzeus.test:3000', api_access_token: 'tok', webhook: 'http://x/webhook', webhook_id: 1 }
      create(:integrations_hook, account: account, app_id: 'crmzeus', settings: settings)
      stub_request(:post, test_url).to_return(status: 200, body: { ERROR: '0', TITULO: 'ok' }.to_json)

      expect(described_class.for_account(account).test_connection).to eq('ok')
    end

    it 'levanta error si no hay integración activa' do
      expect { described_class.for_account(account) }.to raise_error(described_class::Error, /no está activa/)
    end
  end
end
