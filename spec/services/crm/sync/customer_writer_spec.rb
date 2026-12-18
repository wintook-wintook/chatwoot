# frozen_string_literal: true

require 'rails_helper'

# CrmZeus S3 — clientes del ERP → organizations (master2 contpaq.js validate + save 'clientes').
RSpec.describe Crm::Sync::CustomerWriter do
  let(:account) { create(:account) }
  let(:seller) { create(:user, account: account, role: :agent, name: 'Laura') }
  let(:writer) { described_class.new(account, seller) }
  let(:organizations) { account.organizations }
  let!(:mexico) { CrmCountry.create!(account: account, name: 'México') }
  let!(:colima) { CrmState.create!(account: account, country: mexico, name: 'Colima') }
  let!(:city) { CrmCity.create!(account: account, state: colima, name: 'Colima') }
  let!(:mayoreo) { account.crm_lookups.create!(kind: :customer_type, name: 'Mayoreo', erp_id: '7') }

  before do
    Crm::DefaultCatalogs.ensure!(account)
    CatalogCurrencies.for_code(account, 'MXN').update!(erp_id: '1')
    account.payment_terms.create!(name: 'Contado')
    account.account_users.find_by(user: seller).update!(erp_seller_id: '3')
  end

  def row(attributes = {})
    { 'erp_id' => '28', 'code' => 'C0002', 'name' => 'Abarrotes Diana', 'legal_name' => 'Abarrotes Diana SA', 'tax_id' => 'ADI010101AB1',
      'seller_erp_id' => '3', 'seller' => 'Vendedor 3', 'currency_erp_id' => '1', 'credit_days' => 0, 'credit_limit' => 5000,
      'customer_type_erp_id' => '7', 'customer_type' => 'Mayoreo', 'invoice_email' => 'factura@diana.mx', 'cfdi_use' => 'G03',
      'sat_payment_form' => '99', 'addresses' => [address] }.merge(attributes.stringify_keys)
  end

  def address(attributes = {})
    { 'erp_id' => '104', 'primary' => true, 'street' => 'Calle la Luz', 'exterior_number' => '123', 'neighborhood' => 'Centro',
      'city' => 'COLIMA', 'state' => 'Colima', 'country' => 'Mexico', 'postal_code' => '28000', 'phone' => '3121234567' }
      .merge(attributes.stringify_keys)
  end

  def organization(erp_id = '28') = organizations.find_by!(erp_id: erp_id)

  it 'crea el cliente con sus catálogos, su vendedor y su domicilio fiscal; la segunda vez lo actualiza' do
    expect(writer.write(row)).to eq([])
    expect(organization).to have_attributes(name: 'Abarrotes Diana', legal_name: 'Abarrotes Diana SA', key: 'C0002', stage: 'customer',
                                            kind: 'company', tax_id: 'ADI010101AB1', owner: seller, customer_type: mayoreo,
                                            invoice_email: 'factura@diana.mx', cfdi_use: 'G03', sat_payment_form: '99')
    expect([organization.credit_limit.to_i, organization.currency.erp_id, organization.payment_term.name]).to eq([5000, '1', 'Contado'])
    expect(organization.addresses.sole).to have_attributes(is_primary: true, erp_id: '104', street: 'Calle la Luz', city: city,
                                                           tax_id: 'ADI010101AB1', phone: '3121234567')

    writer.write(row(name: 'Abarrotes Diana 2', customer_type_erp_id: nil))
    expect(organizations.count).to eq(1)
    expect(organization).to have_attributes(name: 'Abarrotes Diana 2', customer_type: nil)
  end

  it 'RFC genérico o vacío → empresa sin RFC' do
    writer.write(row(tax_id: 'XAXX010101000'))
    writer.write(row(erp_id: '29', code: 'C0003', name: 'Otro', tax_id: '', addresses: []))

    expect(organizations.pluck(:tax_id)).to eq([nil, nil])
  end

  it 'nombre repetido → «NOMBRE (CLAVE)» con aviso' do
    writer.write(row)

    notes = writer.write(row(erp_id: '29', code: 'C0003', tax_id: nil, addresses: []))

    expect(organization('29').name).to eq('Abarrotes Diana (C0003)')
    expect(notes).to eq(['el nombre ya existe en Wintook; quedó como «Abarrotes Diana (C0003)»'])
  end

  it 'liga la que ya existe sin liga: por clave, por RFC o por nombre; el prospecto pasa a cliente' do
    by_key = organizations.create!(name: 'Por clave', key: 'c0002')
    by_tax_id = organizations.create!(name: 'Por RFC', tax_id: 'OTR010101AB1')
    by_name = organizations.create!(name: 'abarrotes luna')

    writer.write(row)
    writer.write(row(erp_id: '30', code: 'X1', name: 'Otro nombre', tax_id: 'OTR010101AB1', addresses: []))
    writer.write(row(erp_id: '31', code: 'X2', name: 'Abarrotes Luna', tax_id: nil, addresses: []))

    expect([by_key, by_tax_id, by_name].map { |item| item.reload.erp_id }).to eq(%w[28 30 31])
    expect(organizations.count).to eq(3)
    expect(by_key).to be_customer
    expect(by_key.events.last.data).to include('from' => 'prospect', 'to' => 'customer')
  end

  it 'error si la clave ya está ligada a otro cliente del ERP' do
    organizations.create!(name: 'Ligada', key: 'C0002', erp_id: '99')

    expect { writer.write(row) }.to raise_error(Crm::Sync::Error, /ya está ligada a otro cliente del ERP \(id 99\)/)
  end

  it 'error si un catálogo no se ha sincronizado; el vendedor sin usuario solo avisa' do
    expect { writer.write(row(currency_erp_id: '5', currency: 'Euro')) }.to raise_error(Crm::Sync::Error, /«Euro» no ha sido sincronizada/)
    expect { writer.write(row(rating_erp_id: '8', rating: 'Oro')) }.to raise_error(Crm::Sync::Error, /«Oro» no ha sido sincronizado/)
    expect(organizations.count).to eq(0)

    notes = writer.write(row(seller_erp_id: '4', seller: 'OFICINA'))
    expect(notes).to eq(['el vendedor «OFICINA» no está ligado a un usuario (pestaña Vendedores)'])
    expect(organization.owner).to be_nil
  end

  it 'días de crédito → la condición con ese plazo o una nueva «Crédito N días»' do
    term = account.payment_terms.create!(name: 'Quincenal', installments_attributes: [{ account: account, days: 15, percent: 100 }])
    writer.write(row(credit_days: 15))
    expect(organization.payment_term).to eq(term)

    notes = writer.write(row(credit_days: 30))
    expect(organization.payment_term.name).to eq('Crédito 30 días')
    expect(notes).to eq(['se agregó la condición de pago «Crédito 30 días»'])
  end

  it 'el domicilio de envío es consignatario; la ciudad que falta se agrega y la calle vacía no borra' do
    shipping = address(erp_id: '105', primary: false, street: 'Bodega', exterior_number: '9', city: 'Tecomán')

    notes = writer.write(row(addresses: [address, shipping]))
    expect(notes).to eq(['se agregó la ciudad «Tecomán, Colima, México»'])
    expect(organization.addresses.find_by(erp_id: '105')).to have_attributes(is_primary: false, consignee_name: 'Bodega 9')

    writer.write(row(addresses: [address(street: '', city: '')]))
    expect(organization.addresses.find_by(erp_id: '104')).to have_attributes(street: 'Calle la Luz', city: city)
  end

  it 'si la sincronización lo dio de baja y el ERP lo reactivó, vuelve a Activo' do
    writer.write(row)
    organization.update!(status: :inactive, suspension_reason: Crm::Sync::CustomerRetirement::REASON, suspended_on: Date.current)

    expect(writer.write(row)).to eq(['reactivado: volvió a estar activo en el ERP'])
    expect(organization).to have_attributes(status: 'active', suspension_reason: nil)
  end
end
