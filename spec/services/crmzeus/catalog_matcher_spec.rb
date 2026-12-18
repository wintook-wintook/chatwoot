require 'rails_helper'

RSpec.describe Crmzeus::CatalogMatcher do
  let(:client) { instance_double(Crmzeus::Client) }
  let(:matcher) { described_class.new(client) }
  let(:giros) do
    [{ 'GIRO_ID' => 1, 'NOMBRE' => 'General', 'ES_DEFAULT' => 'S' }, { 'GIRO_ID' => 7, 'NOMBRE' => 'Construcción', 'ES_DEFAULT' => 'N' }]
  end

  before { allow(client).to receive(:catalog).with('getLst_Giro', {}).and_return(giros) }

  describe '#id_for' do
    it 'encuentra por nombre sin acentos ni mayúsculas' do
      expect(matcher.id_for(:industry, '  CONSTRUCCION ')).to eq(7)
      expect(matcher.notes).to be_empty
    end

    it 'manda la predeterminada y deja nota si no existe' do
      expect(matcher.id_for(:industry, 'Ferretería')).to eq(1)
      expect(matcher.notes).to eq(['Giro «Ferretería» no existe en CRMZeus: se mandó «General»'])
    end

    it 'manda la predeterminada sin nota si Wintook no tiene valor' do
      expect(matcher.id_for(:industry, nil)).to eq(1)
      expect(matcher.notes).to be_empty
    end

    it 'en actualización (fallback: false) no manda la predeterminada' do
      expect(matcher.id_for(:industry, 'Ferretería', fallback: false)).to be_nil
      expect(matcher.notes).to eq(['Giro «Ferretería» no existe en CRMZeus'])
      expect(matcher.id_for(:industry, nil, fallback: false)).to be_nil
    end

    it 'pide cada catálogo una sola vez' do
      matcher.id_for(:industry, 'General')
      matcher.id_for(:industry, 'Construcción')
      expect(client).to have_received(:catalog).once
    end

    it 'reconoce ES_PREDET como predeterminada' do
      allow(client).to receive(:catalog).with('getLst_TipoCliente', {})
                                        .and_return([{ 'TIPO_CLIENTE_ID' => 3, 'NOMBRE' => 'Mostrador', 'ES_PREDET' => 'S' }])
      expect(matcher.id_for(:customer_type, 'Otro')).to eq(3)
    end

    it 'tolera que CRMZeus aún no tenga getLst_CondicionPago' do
      allow(client).to receive(:catalog).with('getLst_CondicionPago', {}).and_raise(Crmzeus::Client::Error, 'CRMZeus respondió 404')
      expect(matcher.id_for(:payment_term, 'Contado')).to be_nil
      expect(matcher.notes).to eq(['Condición de pago «Contado» no existe en CRMZeus'])
    end

    context 'with un catálogo obligatorio sin predeterminada (SAE)' do
      let(:terms) do
        [{ 'COND_PAGO_ID' => 343, 'NOMBRE' => '15 Días', 'DIAS_PLAZO' => 15, 'ES_PREDET' => 'N' },
         { 'COND_PAGO_ID' => 62_118, 'NOMBRE' => '0 dias', 'DIAS_PLAZO' => 0, 'ES_PREDET' => 'N' },
         { 'COND_PAGO_ID' => 900, 'NOMBRE' => 'Contado', 'DIAS_PLAZO' => 0, 'ES_PREDET' => 'N' }]
      end

      before { allow(client).to receive(:catalog).with('getLst_CondicionPago', {}).and_return(terms) }

      it 'manda la de contado (por nombre) y deja nota aunque Wintook no tenga valor' do
        expect(matcher.id_for(:payment_term, nil)).to eq(900)
        expect(matcher.notes).to eq(['Condición de pago: CRMZeus no tiene predeterminada, se mandó «Contado»'])
      end

      it 'sin «Contado» manda la primera de 0 días' do
        terms.pop
        expect(matcher.id_for(:payment_term, 'Anticipo')).to eq(62_118)
        expect(matcher.notes).to eq(['Condición de pago «Anticipo» no existe en CRMZeus y no tiene predeterminada, se mandó «0 dias»'])
      end

      it 'sin DIAS_PLAZO (otros catálogos) manda la primera' do
        allow(client).to receive(:catalog).with('getLst_TipoCliente', {})
                                          .and_return([{ 'TIPO_CLIENTE_ID' => 5, 'NOMBRE' => 'Cliente', 'ES_PREDET' => 'N' }])
        expect(matcher.id_for(:customer_type, nil)).to eq(5)
      end

      it 'la coincidencia por nombre gana' do
        expect(matcher.id_for(:payment_term, '15 dias')).to eq(343)
        expect(matcher.notes).to be_empty
      end

      it 'en actualización no manda sustituta' do
        expect(matcher.id_for(:payment_term, nil, fallback: false)).to be_nil
        expect(matcher.id_for(:payment_term, 'Anticipo', fallback: false)).to be_nil
      end

      it 'un catálogo opcional sin predeterminada no manda nada' do
        allow(client).to receive(:catalog).with('getLst_Giro', {}).and_return([{ 'GIRO_ID' => 7, 'NOMBRE' => 'Construcción' }])
        expect(matcher.id_for(:industry, nil)).to be_nil
      end
    end

    it 'deja pasar los errores de los catálogos obligatorios' do
      allow(client).to receive(:catalog).with('getLst_Moneda', {}).and_raise(Crmzeus::Client::Error, 'sin red')
      expect { matcher.id_for(:currency, 'Peso') }.to raise_error(Crmzeus::Client::Error, 'sin red')
    end
  end

  describe '#location_ids' do
    let(:account) { create(:account) }
    let(:country) { CrmCountry.create!(account: account, name: 'México') }
    let(:state) { CrmState.create!(account: account, country: country, name: 'Nuevo León') }
    let(:city) { CrmCity.create!(account: account, state: state, name: 'Monterrey') }

    before do
      allow(client).to receive(:catalog).with('getLst_Pais', {}).and_return([{ 'PAIS_ID' => 1, 'NOMBRE' => 'MEXICO' }])
      allow(client).to receive(:catalog).with('getLst_Estado', { PAIS_ID: 1 }).and_return([{ 'ESTADO_ID' => 19, 'NOMBRE' => 'Nuevo Leon' }])
    end

    it 'traduce país, estado y ciudad' do
      allow(client).to receive(:catalog).with('getLst_Ciudad', { ESTADO_ID: 19 }).and_return([{ 'CIUDAD_ID' => 900, 'NOMBRE' => 'MONTERREY' }])
      expect(matcher.location_ids(city)).to eq('PAIS_ID' => 1, 'ESTADO_ID' => 19, 'CIUDAD_ID' => 900)
    end

    it 'con países y estados repetidos busca la ciudad en todos' do
      allow(client).to receive(:catalog).with('getLst_Pais', {})
                                        .and_return([{ 'PAIS_ID' => 1, 'NOMBRE' => 'MEXICO' }, { 'PAIS_ID' => 182, 'NOMBRE' => 'México' }])
      allow(client).to receive(:catalog).with('getLst_Estado', { PAIS_ID: 182 }).and_return([{ 'ESTADO_ID' => 10, 'NOMBRE' => 'Nuevo León' }])
      allow(client).to receive(:catalog).with('getLst_Ciudad', { ESTADO_ID: 19 }).and_return([{ 'CIUDAD_ID' => 1, 'NOMBRE' => 'Apodaca' }])
      allow(client).to receive(:catalog).with('getLst_Ciudad', { ESTADO_ID: 10 }).and_return([{ 'CIUDAD_ID' => 900, 'NOMBRE' => 'Monterrey' }])

      expect(matcher.location_ids(city)).to eq('PAIS_ID' => 182, 'ESTADO_ID' => 10, 'CIUDAD_ID' => 900)
      expect(matcher.notes).to be_empty
    end

    it 'deja nota si la ciudad no existe' do
      allow(client).to receive(:catalog).with('getLst_Ciudad', { ESTADO_ID: 19 }).and_return([])
      expect(matcher.location_ids(city)).to eq('PAIS_ID' => 1, 'ESTADO_ID' => 19)
      expect(matcher.notes.first).to include('Monterrey, Nuevo León, México')
    end

    it 'sin ciudad no manda nada' do
      expect(matcher.location_ids(nil)).to eq({})
    end
  end
end
