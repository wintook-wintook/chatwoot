# frozen_string_literal: true

# Súper Administrador › Constructor — lo que piden en «Construye tu Kontrolya con Dali» y no tenemos (de todas las
# cuentas, junto por tema), lo que más usan que ya existía y cuántas cuentas platican y construyen (CrmBuilder::Report).
# 2026-12-11: también el Tablero de control (Bi::PilotReport): cómo lo usan las cuentas y lo que pidieron y no hay.
#
#   GET /super_admin/crm_builder_reports?days=90   (vacío = desde siempre)
class SuperAdmin::CrmBuilderReportsController < SuperAdmin::ApplicationController
  PERIODS = [30, 90, 365].freeze

  def index
    @days = params[:days].to_i.presence_in(PERIODS)
    @report = CrmBuilder::Report.new(since: @days&.days&.ago).call
    @bi = Bi::PilotReport.new(since: @days&.days&.ago).call # Tablero de control: piloto y lo que piden sin dato
  end
end
