# frozen_string_literal: true

# Súper Administrador › Constructor — lo que piden en «Construye tu Kontrolya con Dali» y no tenemos (de todas las
# cuentas, junto por tema), lo que más usan que ya existía y cuántas cuentas platican y construyen (CrmBuilder::Report).
#
#   GET /super_admin/crm_builder_reports?days=90   (vacío = desde siempre)
class SuperAdmin::CrmBuilderReportsController < SuperAdmin::ApplicationController
  PERIODS = [30, 90, 365].freeze

  def index
    @days = params[:days].to_i.presence_in(PERIODS)
    @report = CrmBuilder::Report.new(since: @days&.days&.ago).call
  end
end
