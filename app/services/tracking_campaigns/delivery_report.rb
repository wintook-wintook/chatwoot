# frozen_string_literal: true

# Cuánto se entregó de una o varias campañas, con los MISMOS números que enseña su pantalla
# (docs/dali_resultados_campanas_plan.md F4). Unidad: el contacto.
#   Vendedor IA (motor 2)  Resultados (Motor2Results): entregado si le llegó cualquiera de sus toques
#   motor 1                su tarjeta en la lista (DeliveryStats): cómo quedó su último envío
# Los dos no dan lo mismo: con varios toques, DeliveryStats cuenta como fallido al que le llegó el primero y no el segundo.
#   TrackingCampaigns::DeliveryReport.new(campaigns).rows
#     → [{ campaign:, channel: 'whatsapp'|'email'|'other', sent:, delivered:, failed:, percent: }] solo las que ya enviaron
#   percent: entregados (también los leídos) ÷ contactos con envío; nil fuera de WhatsApp: el correo no confirma la entrega (D3).
class TrackingCampaigns::DeliveryReport
  def initialize(campaigns)
    @campaigns = campaigns
  end

  def rows
    @campaigns.filter_map do |campaign|
      counts = campaign.engine == '2' ? results_counts(campaign) : stats_counts(campaign)
      row(campaign, **counts) if counts[:sent].positive?
    end
  end

  private

  def row(campaign, sent:, delivered:, failed:)
    channel = channel_of(campaign)
    whatsapp = channel == 'whatsapp'
    { campaign: campaign, channel: channel, sent: sent, delivered: (delivered if whatsapp), failed: failed,
      percent: (delivered * 100.0 / sent if whatsapp) }
  end

  def channel_of(campaign)
    return 'whatsapp' if campaign.inbox&.whatsapp?

    campaign.inbox&.email? ? 'email' : 'other'
  end

  def results_counts(campaign) = TrackingCampaigns::Motor2Results.new(campaign).delivery_counts

  def stats_counts(campaign)
    stats = all_stats[campaign.id] || {}
    { sent: %i[delivered sent unconfirmed retrying failed].sum { |key| stats[key].to_i }, delivered: stats[:delivered].to_i,
      failed: stats[:failed].to_i }
  end

  def all_stats
    @all_stats ||= TrackingCampaigns::DeliveryStats.new(@campaigns.reject { |campaign| campaign.engine == '2' }.map(&:id)).call
  end
end
