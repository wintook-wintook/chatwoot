# frozen_string_literal: true

require 'rails_helper'

# CrmZeus E5 — CRMZeus avisa a Wintook que cambió un cliente ligado (y, desde 2026-12-19, un prospecto).
RSpec.describe 'CRMZeus avisa cambios de un cliente' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator, name: 'Ana Laura Hernández') }
  let(:url) { "/api/v1/accounts/#{account.id}/integrations/crmzeus/customers" }
  let(:country) { CrmCountry.create!(account: account, name: 'México') }
  let(:jalisco) { CrmState.create!(account: account, country: country, name: 'Jalisco') }
  let(:city) { CrmCity.create!(account: account, state: jalisco, name: 'Guadalajara') }
  let(:organization) do
    account.organizations.create!(name: 'Ferretería Sol', stage: :customer, key: 'C-55', crmzeus_id: 55, tax_id: 'XAXX010101000')
  end
  let(:body) do
    { CLIENTE_ID: 55, CLAVE: '      C-55', RAZON_SOCIAL: 'Ferretería Sol SA de CV', NOMBRE_COMERCIAL: 'Ferretería Sol',
      RFC_CURP: 'FSO010101AB1', TELEFONO1: '3312345678', TELEFONO2: nil, EMAIL: 'ventas@sol.mx', CORREO_ENVIO: nil,
      USO_CFDI: 'G03', FORMA_PAGO_SAT: '99', LIMITE_CREDITO: 5000, ESTATUS: 'C', FECHA_SUSP: '2026-12-01', CAUSA_SUSP: 'Adeudo',
      COBRAR_IMPTOS: true, RETIENE_IMPTOS: false, RESPETAR_VENDEDOR: 'S',
      VENDEDOR_ID: 8222, VENDEDOR: 'ANA LAURA HERNANDEZ', COND_PAGO_ID: 343, COND_PAGO: '15 DIAS', GIRO_ID: 3, GIRO: 'Ferretería',
      ZONA_CLIENTE_ID: 9, ZONA_CLIENTE: 'Occidente', ORIGEN_ID: nil, ORIGEN: nil,
      NOMBRE_CALLE: 'Av. Juárez', NUM_EXTERIOR: '100', NUM_INTERIOR: nil, COLONIA: 'Centro', CODIGO_POSTAL: '44100',
      CIUDAD_ID: 68_920, CIUDAD: 'GUADALAJARA', ESTADO_ID: 10_242, ESTADO: 'JALISCO', PAIS_ID: 182, PAIS: 'MEXICO' }
  end

  def post_body(payload = body, user: admin)
    post url, params: payload, headers: { api_access_token: user.access_token.token }, as: :json
  end

  before do
    create(:integrations_hook, account: account, app_id: 'crmzeus',
                               settings: { api_url_base: 'http://crmzeus.test:3000', api_access_token: 'tok', webhook: 'http://x', webhook_id: 1 })
    organization.addresses.create!(account: account, consignee_name: 'Principal', is_primary: true, street: 'Vieja', city: city)
    PaymentTerm.create!(account: account, name: '15 días')
    CrmLookup.create!(account: account, kind: :industry, name: 'Ferreteria')
  end

  it 'actualiza la organización, sus catálogos por nombre y deja notas' do
    post_body

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['notes']).to eq(['Zona «Occidente» no existe en Wintook'])
    organization.reload
    expect(organization).to have_attributes(legal_name: 'Ferretería Sol SA de CV', key: 'C-55', tax_id: 'FSO010101AB1',
                                            phone_number: '3312345678', email: 'ventas@sol.mx', cfdi_use: 'G03', status: 'credit_suspended',
                                            suspended_on: Date.new(2026, 12, 1), suspension_reason: 'Adeudo', respect_seller: true,
                                            owner: admin, updated_by: admin)
    expect(organization.credit_limit.to_f).to eq(5000.0)
    expect(organization.payment_term.name).to eq('15 días')
    expect(organization.industry.name).to eq('Ferreteria')
  end

  it 'actualiza el domicilio principal y deja la bitácora a nombre del usuario' do
    post_body

    expect(organization.addresses.first).to have_attributes(street: 'Av. Juárez', exterior_number: '100', neighborhood: 'Centro',
                                                            postal_code: '44100', city: city, tax_id: 'FSO010101AB1')
    event = organization.events.last
    expect(event).to have_attributes(action: 'crmzeus_update', user: admin)
    expect(event.data['fields']).to include('legal_name', 'address.street')
  end

  it 'no lo manda de regreso a CRMZeus' do
    post_body

    expect(a_request(:any, /crmzeus.test/)).not_to have_been_made
  end

  it 'agrega la ciudad si el estado existe y la ciudad no' do
    post_body(body.merge(CIUDAD: 'Zacoalco'))

    expect(response.parsed_body['notes']).to include('Se agregó la ciudad «Zacoalco, JALISCO, MEXICO» a Wintook')
    expect(organization.addresses.first.reload.city).to have_attributes(name: 'Zacoalco', state: jalisco)
  end

  it 'conserva la calle y el nombre si vienen vacíos, y la clave si ya es de otra organización' do
    account.organizations.create!(name: 'Otra', key: 'X-1')

    post_body(body.merge(NOMBRE_CALLE: nil, NOMBRE_COMERCIAL: nil, CLAVE: 'X-1'))

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['notes']).to include('Clave «X-1» ya la usa otra organización de Wintook')
    expect(organization.reload).to have_attributes(name: 'Ferretería Sol', key: 'C-55')
    expect(organization.addresses.first.street).to eq('Vieja')
  end

  describe 'cliente que no está ligado en Wintook' do
    let(:new_body) do
      body.merge(CLIENTE_ID: 777, CLAVE: 'N-777', NOMBRE_COMERCIAL: 'Abarrotes Luna', RAZON_SOCIAL: 'Luna SA', RFC_CURP: 'LUN010101AA1')
    end

    it 'lo da de alta como cliente ligado, con su domicilio y el vendedor como responsable' do
      post_body(new_body)

      expect(response.parsed_body).to include('error' => false, 'mode' => 'created')
      created = account.organizations.find_by(crmzeus_id: 777)
      expect(created).to have_attributes(name: 'Abarrotes Luna', legal_name: 'Luna SA', key: 'N-777', stage: 'customer',
                                         kind: 'company', owner: admin, created_by: admin)
      expect(created.addresses.first).to have_attributes(is_primary: true, street: 'Av. Juárez', city: city)
      expect(created.events.last.data).to include('mode' => 'created')
    end

    it 'sin vendedor que coincida, el responsable es quien guardó en CRMZeus' do
      seller = create(:user, account: account, role: :agent, name: 'Otro')

      post_body(new_body.merge(VENDEDOR: 'NADIE'), user: seller)

      expect(account.organizations.find_by(crmzeus_id: 777).owner).to eq(seller)
    end

    it 'agrega país, estado y ciudad si no existen' do
      post_body(new_body.merge(CIUDAD: 'Tecomán', ESTADO: 'Colima', PAIS: 'Guatemala'))

      address = account.organizations.find_by(crmzeus_id: 777).addresses.first
      expect(address.city).to have_attributes(name: 'Tecomán')
      expect(address.city.state).to have_attributes(name: 'Colima')
      expect(address.city.state.country).to have_attributes(name: 'Guatemala')
    end

    it 'liga la que ya existe sin ligar con el mismo RFC y la pasa a cliente' do
      prospect = account.organizations.create!(name: 'Luna (prospecto)', tax_id: 'LUN010101AA1')
      prospect.addresses.create!(account: account, consignee_name: 'Principal', is_primary: true, street: 'Calle 1', city: city)

      post_body(new_body)

      expect(response.parsed_body).to include('mode' => 'linked', 'organization_id' => prospect.id)
      expect(prospect.reload).to have_attributes(crmzeus_id: 777, stage: 'customer', name: 'Abarrotes Luna')
      expect(account.organizations.where(tax_id: 'LUN010101AA1').count).to eq(1)
      expect(prospect.events.find_by(action: 'stage').data).to include('from' => 'prospect', 'to' => 'customer', 'crmzeus_id' => 777)
    end

    it 'liga por nombre si el RFC es genérico' do
      same = account.organizations.create!(name: 'abarrotes luna')

      post_body(new_body.merge(RFC_CURP: 'XAXX010101000'))

      expect(response.parsed_body).to include('mode' => 'linked', 'organization_id' => same.id)
    end

    it '422 si la que coincide ya está ligada a otro cliente de CRMZeus' do
      account.organizations.create!(name: 'Abarrotes Luna', crmzeus_id: 555)

      post_body(new_body)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['message']).to include('555')
      expect(account.organizations.find_by(crmzeus_id: 777)).to be_nil
    end
  end

  # 2026-12-19: CRMZeus también avisa de sus prospectos (TIPO_ORG 2).
  describe 'prospectos' do
    let(:prospect_body) do
      body.merge(TIPO_ORG: 2, CLIENTE_ID: 888, CLAVE: nil, NOMBRE_COMERCIAL: 'Taller Norte', RAZON_SOCIAL: 'Taller Norte SA',
                 RFC_CURP: 'TNO010101AA1', NOMBRE_CALLE: nil, CIUDAD: nil, ESTADO: nil, PAIS: nil)
    end

    it 'da de alta el prospecto nuevo como prospecto ligado, sin calle ni ciudad' do
      post_body(prospect_body)

      expect(response.parsed_body).to include('error' => false, 'mode' => 'created')
      expect(account.organizations.find_by(crmzeus_id: 888)).to have_attributes(name: 'Taller Norte', stage: 'prospect')
    end

    it 'actualiza el prospecto ligado y sigue como prospecto' do
      prospect = account.organizations.create!(name: 'Taller', crmzeus_id: 888)

      post_body(prospect_body)

      expect(response.parsed_body).to include('mode' => 'updated', 'organization_id' => prospect.id)
      expect(prospect.reload).to have_attributes(name: 'Taller Norte', stage: 'prospect')
    end

    it 'si llega como cliente un prospecto ligado (lo convirtieron en CRMZeus), lo pasa a cliente con su evento' do
      prospect = account.organizations.create!(name: 'Taller', crmzeus_id: 888)

      post_body(prospect_body.merge(TIPO_ORG: 1, NOMBRE_CALLE: 'Av. Juárez', CIUDAD: 'GUADALAJARA', ESTADO: 'JALISCO', PAIS: 'MEXICO'))

      expect(response).to have_http_status(:ok)
      expect(prospect.reload).to be_customer
      expect(prospect.events.find_by(action: 'stage').data).to include('to' => 'customer', 'crmzeus_id' => 888)
    end

    it 'un cliente ligado de Wintook no regresa a prospecto: queda nota' do
      post_body(body.merge(TIPO_ORG: 2))

      expect(response.parsed_body['notes']).to include('En Kontrolya CRM Administrativo es prospecto; en Wintook sigue como cliente')
      expect(organization.reload).to be_customer
    end

    it '422 si el prospecto coincide con un cliente de Wintook sin ligar' do
      customer = account.organizations.create!(name: 'Otra', stage: :customer, tax_id: 'TNO010101AA1')

      post_body(prospect_body)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['message']).to eq(I18n.t('organizations.crmzeus_incoming.customer_in_wintook', name: 'Otra'))
      expect(customer.reload.crmzeus_id).to be_nil
    end

    it '422 con un TIPO_ORG que no es cliente ni prospecto' do
      post_body(prospect_body.merge(TIPO_ORG: 3))

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['message']).to eq(I18n.t('organizations.crmzeus_incoming.invalid_type', value: '3'))
    end
  end

  it '422 si la cuenta no tiene la integración' do
    account.hooks.destroy_all

    post_body

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['message']).to eq(I18n.t('organizations.crmzeus_incoming.not_enabled'))
  end

  it '401 sin token válido' do
    post url, params: body, headers: { api_access_token: 'falso' }, as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  describe 'permisos' do
    let(:seller) { create(:user, account: account, role: :agent) }

    def give_role(user, key)
      role = AccessRole.for_account(account).find { |access_role| access_role.key == key }
      user.account_users.find_by(account: account).update!(access_role: role)
    end

    it 'con «solo lo suyo» actualiza un cliente que no está a su cargo' do
      give_role(seller, 'seller')

      post_body(user: seller)

      expect(response).to have_http_status(:ok)
      expect(organization.reload.legal_name).to eq('Ferretería Sol SA de CV')
    end

    it '403 si no puede editar Clientes' do
      give_role(seller, 'viewer')

      post_body(user: seller)

      expect(response).to have_http_status(:forbidden)
    end

    it 'el Distribuidor solo actualiza las que ve: no liga ni da de alta' do
      give_role(seller, 'distributor')

      post_body(body.merge(CLIENTE_ID: 777, NOMBRE_COMERCIAL: 'Nueva'), user: seller)
      post_body(user: seller)

      expect(response).to have_http_status(:not_found)
      expect(account.organizations.find_by(crmzeus_id: 777)).to be_nil
    end
  end
end
