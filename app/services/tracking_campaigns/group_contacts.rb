# frozen_string_literal: true

require 'csv'

# Los contactos de un grupo de Resultados (Motor2Results::GROUPS), con cuántos son en total y, en «Falló el envío» de
# WhatsApp, por qué motivo (docs/dali_resultados_campanas_plan.md F3). error: solo los de ese motivo.
#   list = TrackingCampaigns::GroupContacts.new(campaign, 'send_failed', error: '131026')
#   list.page → { contacts:, total:, reasons: } hasta MAX_LIST (la lista en pantalla)
#   list.csv  → todos, para «Descargar lista»
class TrackingCampaigns::GroupContacts
  HEADERS = %w[Nombre Teléfono Correo Conversación Motivo].freeze
  BOM = "\uFEFF" # para que Excel lea los acentos

  def initialize(campaign, group, error: nil)
    @results = TrackingCampaigns::Motor2Results.new(campaign)
    @all = @results.group_scope(group.to_s) || ContactTracking.none
    @failures = TrackingCampaigns::FailureReasons.new(@all) if group.to_s == 'send_failed' && campaign.inbox&.whatsapp?
    @error = error.presence
  end

  def page
    { contacts: rows(TrackingCampaigns::Motor2Results::MAX_LIST), total: scope.count, reasons: @failures ? @failures.summary : [] }
  end

  def csv
    BOM + CSV.generate do |out|
      out << HEADERS
      rows.each { |row| out << csv_line(row) }
    end
  end

  private

  def scope = @failures && @error ? @failures.scope(@error) : @all

  def rows(limit = nil)
    scope.includes(:contact, :conversation).order(:id).limit(limit).map do |tracking|
      @results.contact_row(tracking).merge(reason: @failures&.title_for(tracking.id))
    end
  end

  def csv_line(row)
    [plain(row[:name]), row[:phone_number], plain(row[:email]), row[:conversation_id], plain(row[:reason] || row[:error])]
  end

  # Un nombre que empieza como fórmula (=, +, -, @) no se ejecuta al abrirlo en Excel.
  def plain(text) = text.to_s.match?(/\A[=+\-@\t\r]/) ? "'#{text}" : text
end
