require 'rails_helper'

RSpec.describe Crmzeus::CustomerPayload do
  let(:account) { create(:account) }
  let(:owner) { create(:user, account: account, name: 'Ana López') }
  let(:matcher) { instance_double(Crmzeus::CatalogMatcher, location_ids: {}) }
  let(:organization) do
    Organization.create!(account: account, name: 'Ferretería Sol', legal_name: 'FERRETERIA SOL SA DE CV', key: 'C-001',
                         tax_id: 'FSO010101AAA', phone_number: '8111111111', email: 'ventas@sol.mx', invoice_email: 'fact@sol.mx',
                         cfdi_use: 'G03', sat_payment_form: '03', credit_limit: 5000, charge_taxes: true, withholds_taxes: false,
                         respect_seller: true, owner: owner, stage: :customer,
                         industry: CrmLookup.create!(account: account, kind: :industry, name: 'Ferretería'))
  end

  before do
    allow(matcher).to receive(:id_for).and_return(nil)
    allow(matcher).to receive(:id_for).with(:industry, 'Ferretería', fallback: true).and_return(7)
    allow(matcher).to receive(:id_for).with(:seller, 'Ana López', fallback: true).and_return(4)
  end

  it 'arma el alta como cliente sin ids de liga' do
    body = described_class.new(organization, matcher).body

    expect(body).to include('TIPO_ORG' => 1, 'RAZON_SOCIAL' => 'FERRETERIA SOL SA DE CV', 'NOMBRE_COMERCIAL' => 'Ferretería Sol',
                            'CLAVE' => 'C-001', 'RFC_CURP' => 'FSO010101AAA', 'TELEFONO1' => '8111111111', 'EMAIL' => 'ventas@sol.mx',
                            'CORREO_ENVIO' => 'fact@sol.mx', 'USO_CFDI' => 'G03', 'FORMA_PAGO_SAT' => '03', 'LIMITE_CREDITO' => 5000.0,
                            'ESTATUS' => 'A', 'COBRAR_IMPTOS' => true, 'RETIENE_IMPTOS' => false, 'RESPETAR_VENDEDOR' => true,
                            'GIRO_ID' => 7, 'VENDEDOR_ID' => 4)
    expect(body.keys).not_to include('CLIENTE_ID', 'CLAVE_CLIENTE_ID', 'DIR_CLI_ID', 'NOMBRE_CALLE')
  end

  it 'manda los ids de la liga para actualizar' do
    organization.update!(crmzeus_id: 55, crmzeus_key_id: 56, crmzeus_address_id: 57)
    body = described_class.new(organization, matcher).body

    expect(body).to include('CLIENTE_ID' => 55, 'CLAVE_CLIENTE_ID' => 56, 'DIR_CLI_ID' => 57)
    expect(matcher).to have_received(:id_for).with(:industry, 'Ferretería', fallback: false)
  end

  it 'usa la razón social = nombre si no hay razón social' do
    organization.update!(legal_name: nil)
    expect(described_class.new(organization, matcher).body['RAZON_SOCIAL']).to eq('Ferretería Sol')
  end

  it 'toma el domicilio principal, con sus datos por encima de los de la organización' do
    organization.addresses.create!(account: account, consignee_name: 'Otra', street: 'Secundaria')
    organization.addresses.create!(account: account, consignee_name: 'Principal', is_primary: true, street: 'Av. Juárez',
                                   exterior_number: '100', interior_number: 'B', neighborhood: 'Centro', town: 'Monterrey',
                                   reference: 'Frente al parque', postal_code: '64000', tax_id: 'XAXX010101000', phone: '8122222222')
    allow(matcher).to receive(:location_ids).and_return('CIUDAD_ID' => 900, 'ESTADO_ID' => 19, 'PAIS_ID' => 1)

    body = described_class.new(organization.reload, matcher).body

    expect(body).to include('NOMBRE_CALLE' => 'Av. Juárez', 'NUM_EXTERIOR' => '100', 'NUM_INTERIOR' => 'B', 'COLONIA' => 'Centro',
                            'POBLACION' => 'Monterrey', 'REFERENCIA' => 'Frente al parque', 'CODIGO_POSTAL' => '64000',
                            'CIUDAD_ID' => 900, 'ESTADO_ID' => 19, 'PAIS_ID' => 1,
                            'RFC_CURP' => 'XAXX010101000', 'TELEFONO1' => '8122222222')
  end

  describe 'campos borrados en Wintook' do
    let(:blank_attributes) do
      { tax_id: nil, phone_number: '', email: nil, invoice_email: nil, cfdi_use: nil, sat_payment_form: nil, key: nil,
        industry: nil, owner: nil, respect_seller: false }
    end

    it 'en el alta no se mandan' do
      organization.update!(blank_attributes)
      body = described_class.new(organization, matcher).body

      expect(body.keys).not_to include('RFC_CURP', 'TELEFONO1', 'EMAIL', 'CORREO_ENVIO', 'USO_CFDI', 'GIRO_ID', 'VENDEDOR_ID', 'CLAVE')
    end

    it 'en la actualización van en null para borrarlos en CRMZeus' do
      organization.update!(blank_attributes.merge(crmzeus_id: 55))
      body = described_class.new(organization, matcher).body

      expect(body).to include('RFC_CURP' => nil, 'TELEFONO1' => nil, 'TELEFONO2' => nil, 'EMAIL' => nil, 'CORREO_ENVIO' => nil,
                              'USO_CFDI' => nil, 'FORMA_PAGO_SAT' => nil, 'FECHA_SUSP' => nil, 'CAUSA_SUSP' => nil,
                              'GIRO_ID' => nil, 'CALIFICACION_ID' => nil, 'ORIGEN_ID' => nil, 'ZONA_CLIENTE_ID' => nil,
                              'VENDEDOR_ID' => nil)
    end

    it 'en la actualización no manda vacíos los obligatorios de CRMZeus, la CLAVE ni los ids de la liga' do
      organization.update!(blank_attributes.merge(crmzeus_id: 55))
      body = described_class.new(organization, matcher).body

      expect(body.keys).not_to include('CLAVE', 'CLAVE_CLIENTE_ID', 'DIR_CLI_ID', 'TIPO_CLIENTE_ID', 'MONEDA_ID', 'COND_PAGO_ID',
                                       'NOMBRE_CALLE', 'CIUDAD_ID', 'ESTADO_ID', 'PAIS_ID')
    end

    it 'en la actualización un catálogo sin coincidencia en CRMZeus no se manda (conserva el suyo)' do
      organization.update!(crmzeus_id: 55)
      body = described_class.new(organization, matcher).body # Ferretería sin coincidencia con fallback: false

      expect(body.keys).not_to include('GIRO_ID')
    end

    it 'con «respetar vendedor» el vendedor vacío no se manda' do
      organization.update!(blank_attributes.merge(crmzeus_id: 55, respect_seller: true))
      expect(described_class.new(organization, matcher).body.keys).not_to include('VENDEDOR_ID')
    end

    it 'con domicilio principal borra sus datos vacíos menos la calle y la ciudad' do
      organization.addresses.create!(account: account, consignee_name: 'Principal', is_primary: true, street: 'Av. Juárez')
      organization.update!(crmzeus_id: 55) # sin ciudad: se liga después (ligado, el domicilio exige ciudad)
      body = described_class.new(organization.reload, matcher).body

      expect(body).to include('NOMBRE_CALLE' => 'Av. Juárez', 'NUM_EXTERIOR' => nil, 'NUM_INTERIOR' => nil, 'COLONIA' => nil,
                              'POBLACION' => nil, 'REFERENCIA' => nil, 'CODIGO_POSTAL' => nil)
      expect(body.keys).not_to include('CIUDAD_ID')
    end
  end
end
