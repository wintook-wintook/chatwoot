# frozen_string_literal: true

require 'rails_helper'

# Súper Administrador › Constructor: lo que piden y no tenemos (junto por tema y por cuenta) y cuántos construyen.
RSpec.describe CrmBuilder::Report do
  let(:one) { create(:account, name: 'Taller Uno') }
  let(:two) { create(:account, name: 'Despacho Dos') }

  def blueprint(account, requests, status: 'draft', features: [])
    AccountBlueprint.create!(account: account, status: status, built_at: (status == 'built' ? Time.current : nil),
                             data: { 'requests' => requests, 'features' => features },
                             messages: [{ 'role' => 'user', 'content' => 'hola', 'at' => Time.current.iso8601 }])
  end

  # La base de pruebas es la de desarrollo: se mide lo que agregan estas cuentas, no el total.
  def portal_count(report) = report[:features].find { |row| row.first == 'tareas_cliente' }&.last.to_i

  it 'junta la misma solicitud con otras palabras y cuenta cuentas, no pláticas' do
    before = described_class.new.call
    blueprint(one, ['quiero facturar electrónico'], status: 'built', features: ['tareas_cliente'])
    blueprint(one, ['quiero facturar electrónico', 'Nómina']) # el borrador que siguió a la construcción
    blueprint(two, ['Facturación electrónica'], features: ['tareas_cliente'])

    report = described_class.new.call
    factura = report[:requests].find { |topic| topic[:texts].include?('Facturación electrónica') }
    expect(factura[:count]).to eq(2)
    expect(factura[:texts]).to contain_exactly('quiero facturar electrónico', 'Facturación electrónica')
    expect(report[:requests].pluck(:text)).to include('Nómina')
    expect(portal_count(report) - portal_count(before)).to eq(2)
    expect(report[:funnel][:chatted] - before[:funnel][:chatted]).to eq(2)
    expect(report[:funnel][:built] - before[:funnel][:built]).to eq(1)
  end
end
