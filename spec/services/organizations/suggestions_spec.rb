# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizaciones O4 — asistente para los contactos que ya existían.
RSpec.describe Organizations::Suggestions do
  let(:account) { create(:account) }
  let(:service) { described_class.new(account: account, contacts: account.contacts) }
  let(:iguala) { account.contract_types.create!(name: 'Iguala') }

  before { CaseSetting.for_account(account).update!(organization_rules: {}) }

  it 'agrupa por dominio (no correo gratuito; la empresa escrita ya no cuenta) y propone cliente si hay contrato' do
    luis = create(:contact, account: account, email: 'luis@acme.mx', additional_attributes: { 'company_name' => 'Otra SA' })
    ana = create(:contact, account: account, email: 'ana@acme.mx')
    beto = create(:contact, account: account, email: 'beto@globex.com')
    create(:contact, account: account, email: 'pepe@gmail.com')
    casa = create(:contact, account: account, name: 'Casa Pérez', email: 'casa@gmail.com')
    account.contracts.create!(contact: casa, contract_type: iguala, title: 'Monitoreo', price: 1, starts_on: Date.current)

    suggestions = service.call
    expect(suggestions.size).to eq(3)
    acme = suggestions.find { |s| s[:name] == 'acme.mx' }
    expect(acme[:contacts].pluck('id')).to contain_exactly(luis.id, ana.id)
    expect(suggestions.find { |s| s[:name] == 'globex.com' }).to include(source: :domain, email_domain: 'globex.com')
    expect(suggestions.pluck(:source)).not_to include(:company)
    expect(suggestions.find { |s| s[:source] == :person }).to include(name: 'Casa Pérez', kind: 'general_public',
                                                                      stage: 'customer')
    expect(suggestions.first[:stage]).to eq('customer')
    expect(beto.reload.organization_id).to be_nil
  end

  it 'aplica solo lo confirmado y liga a una organización existente con el mismo dominio' do
    existing = account.organizations.create!(name: 'Acme', email_domain: 'acme.mx')
    luis = create(:contact, account: account, email: 'luis@acme.mx')
    beto = create(:contact, account: account, email: 'beto@globex.com')
    acme = service.call.find { |s| s[:name] == 'Acme' }
    expect(acme[:existing_organization_id]).to eq(existing.id)

    result = service.apply([acme.slice(:name, :kind, :stage, :existing_organization_id)
                                .merge(contact_ids: [luis.id])], nil)
    expect(result).to eq(created: 0, linked: 1)
    expect(luis.reload.organization).to eq(existing)
    expect(beto.reload.organization_id).to be_nil
  end
end
