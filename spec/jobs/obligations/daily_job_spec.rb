# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores F2 — el proceso diario genera el mes, avisa y pide documentos solo con la capacidad.
RSpec.describe Obligations::DailyJob do
  let(:account) { create(:account) }
  let(:organization) { Organization.create!(account: account, name: 'Abarrotes Luna') }

  before do
    create(:contact, account: account, organization: organization)
    account.case_types.create!(name: 'Soporte', case_class: :support)
    type = Obligations::Presets.add!(account, %w[isr_iva]).first
    ObligationAssignment.create!(account: account, obligation_type: type, organization: organization)
    DocumentRequest.create!(account: account, organization: organization, name: 'Estados de cuenta')
  end

  it 'genera obligaciones y pide documentos del mes' do
    described_class.perform_now
    expect(ClientObligation.where(account: account).count).to eq(1)
    expect(DocumentRequest.last.last_period).to eq(Date.current.strftime('%Y-%m'))
  end

  it 'sin las capacidades no hace nada' do
    account.update!(custom_attributes: { 'kontrolya' => { 'capabilities' => { 'obligations' => false, 'client_documents' => false } } })
    described_class.perform_now
    expect(ClientObligation.where(account: account)).to be_empty
    expect(DocumentRequest.last.last_period).to be_nil
  end
end
