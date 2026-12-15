# frozen_string_literal: true

# Campaña con IA · Comunicar — hasta dónde llegó, como las palomitas de WhatsApp. Cada contacto al que ya le salió el
# mensaje cae en UN grupo:
#   seen         lo vio: palomitas azules en cualquiera de sus mensajes, contestó o dio clic en una liga
#   arrived      ✓✓ entregado, sin leer (también el que tiene apagadas las confirmaciones de lectura)
#   on_way       ✓ enviado, sin entregar (en correo no hay palomitas: enviado y sin señal de que lo vio)
#   send_failed  no se pudo enviar (sin reintento pendiente) o rebotó
#
#   TrackingCampaigns::CommunicateReach.new(trackings, sent:, seen:, whatsapp:).call → { seen:, arrived:, … }
class TrackingCampaigns::CommunicateReach
  GROUPS = %w[seen arrived on_way send_failed].freeze

  attr_reader :seen

  def initialize(trackings, sent:, seen:, whatsapp:)
    @trackings = trackings
    @sent = sent
    @seen = seen
    @whatsapp = whatsapp
  end

  def call
    counts = { seen: seen.count, on_way: on_way.count, send_failed: send_failed.count }
    @whatsapp ? counts.merge(arrived: arrived.count) : counts
  end

  def arrived = without(@trackings.where(id: deliveries.where(status: 'delivered').select(:contact_tracking_id)), seen)

  def send_failed
    rejected = deliveries.where(status: 'failed', next_retry_at: nil).select(:contact_tracking_id)
    failed = @trackings.where(status: 'failed').or(@trackings.where(id: rejected)).or(@trackings.where(prospect_exit: 'bounced'))
    without(failed, seen, arrived)
  end

  def on_way = without(@sent, seen, arrived, send_failed)

  private

  def deliveries = TrackingDelivery.where(contact_tracking_id: @trackings.select(:id))

  def without(scope, *others) = others.reduce(scope) { |rest, other| rest.where.not(id: other.select(:id)) }
end
