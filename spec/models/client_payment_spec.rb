# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores F2 · C-PAGO-CLI — el cliente sube su comprobante en su portal, el despacho lo confirma o
# se lo regresa, y le recordamos el pago 3 días antes y el día (una vez cada uno).
RSpec.describe ClientPayment do
  let(:account) { create(:account) }
  let(:owner) { create(:user, account: account, role: :administrator) }
  let(:organization) { Organization.create!(account: account, name: 'Abarrotes Luna') }
  let!(:contact) { create(:contact, account: account, name: 'Rosa Luna', organization_id: organization.id) }
  let(:payment) do
    described_class.create!(account: account, organization: organization, user: owner, concept: 'Impuestos de noviembre',
                            amount: 5320, due_on: Date.new(2026, 12, 17), note: 'Línea de captura 0123')
  end
  let(:file) { fixture_file_upload(Rails.root.join('spec/assets/avatar.png'), 'image/png') }

  it 'el cliente reporta con comprobante, se avisa al responsable y se confirma o regresa' do
    expect { payment.report!(file: nil) }.to raise_error(ArgumentError)
    expect { payment.report!(file: file, contact: contact) }.to change { CaseTask.where(assignee: owner).count }.by(1)
    expect(payment.reload).to have_attributes(status: 'reported')
    expect(payment.proof).to be_attached
    expect { payment.report!(file: file) }.to raise_error(ArgumentError)

    payment.return!('El comprobante no se lee')
    expect(payment.reload).to have_attributes(status: 'pending', note: 'El comprobante no se lee', reported_at: nil)
    payment.report!(file: file, contact: contact)
    payment.confirm!(owner)
    expect(payment.reload).to have_attributes(status: 'confirmed', confirmed_by_id: owner.id)
  end

  it 'recuerda 3 días antes y el día, sin repetir; vencido es pendiente con fecha pasada' do
    notices = ClientPayments::Notices.new(payment)
    allow(CustomerNotice).to receive(:new).and_return(instance_double(CustomerNotice, deliver: :sent))
    expect(notices.remind!(Date.new(2026, 12, 13))).to be(false)
    expect(notices.remind!(Date.new(2026, 12, 14))).to be(true)
    expect(ClientPayments::Notices.new(payment.reload).remind!(Date.new(2026, 12, 15))).to be(false)
    expect(ClientPayments::Notices.new(payment.reload).remind!(Date.new(2026, 12, 17))).to be(true)
    expect(ClientPayments::Notices.new(payment.reload).remind!(Date.new(2026, 12, 17))).to be(false)
    expect(payment.state(Date.new(2026, 12, 18))).to eq('overdue')
  end

  it 'el proceso diario solo recuerda con la capacidad prendida' do
    payment
    allow(CustomerNotice).to receive(:new).and_return(instance_double(CustomerNotice, deliver: :sent))
    catalog = Kontrolya::Capabilities::CATALOG
    capability_off(:client_payments)
    ClientPayments::DailyJob.perform_now(Date.new(2026, 12, 15))
    expect(payment.reload.reminded_on).to be_nil

    stub_const('Kontrolya::Capabilities::CATALOG', catalog)
    # Va siempre con Obligaciones: prendida en el sector de los despachos (Servicios profesionales).
    account.update!(custom_attributes: { 'kontrolya' => { 'sector' => 'professional_services' } })
    ClientPayments::DailyJob.perform_now(Date.new(2026, 12, 15))
    expect(payment.reload.reminded_on).to eq(Date.new(2026, 12, 15))
  end
end
