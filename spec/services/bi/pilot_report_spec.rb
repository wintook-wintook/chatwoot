# frozen_string_literal: true

require 'rails_helper'

# Súper Administrador › Constructor: el Tablero de control (piloto y lo que piden sin dato). Se pinta la vista sin el
# layout (los paquetes del Súper Administrador no se compilan en pruebas).
RSpec.describe Bi::PilotReport do
  let(:account) { create(:account, name: 'Ferretería Piloto') }

  it 'mide aperturas y junta lo que pidieron sin dato, y la pantalla lo muestra' do
    admin = create(:user, account: account, role: :administrator)
    board = account.bi_dashboards.create!(name: 'Ventas', user: admin)
    2.times { board.count_open! }
    BiRequest.note!(account: account, user: admin, question: 'compras por proveedor', case_kind: 'C', source: 'dali')

    report = described_class.new.call
    expect(report[:accounts].find { |row| row[:id] == account.id }).to include(boards: 1, opens_week: 2.0, gaps: 1)

    html = SuperAdmin::CrmBuilderReportsController.render(template: 'super_admin/crm_builder_reports/index', layout: false,
                                                          assigns: { days: nil, report: CrmBuilder::Report.new.call, bi: report })
    expect(html).to include('Tablero de control · cómo lo usan', 'Ferretería Piloto', '[C] compras por proveedor')
  end
end
