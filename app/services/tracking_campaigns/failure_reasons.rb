# frozen_string_literal: true

# Por qué no se entregó, en un grupo de seguimientos de WhatsApp (docs/dali_resultados_campanas_plan.md F3): el código de
# Meta del último envío fallido de cada uno. Sin código (falló antes de salir) → NONE.
#   reasons = TrackingCampaigns::FailureReasons.new(trackings)
#   reasons.summary       → [{ code: '131026', title: 'El mensaje no se pudo…', action: 'Revisa el número…', count: 218 }, …]
#   reasons.scope('131026') → los seguimientos de ese motivo · reasons.title_for(tracking.id)
class TrackingCampaigns::FailureReasons
  NONE = 'none'
  NONE_TITLE = 'No se pudo enviar (Meta no dio motivo)'

  def initialize(trackings)
    @trackings = trackings
  end

  def summary
    counts = codes.values.tally.sort_by { |code, count| [-count, code] }
    counts.map { |code, count| { code: code, title: titles[code], action: findings[code]&.action, count: count } }
  end

  def scope(code) = @trackings.where(id: codes.select { |_, value| value == code.to_s }.keys)

  def title_for(tracking_id) = titles[codes[tracking_id]]

  private

  # { seguimiento => código }
  def codes
    @codes ||= @trackings.pluck(:id).index_with { |id| last_failed.dig(id, 0).presence || NONE }
  end

  def last_failed
    @last_failed ||= TrackingDelivery.where(contact_tracking_id: @trackings.select(:id), status: 'failed').order(:id)
                                     .pluck(:contact_tracking_id, :error_code, :error_title).to_h { |id, code, title| [id, [code, title]] }
  end

  def findings
    @findings ||= last_failed.values.uniq(&:first).select { |code, _| code.present? }.to_h do |code, title|
      [code, Support::ErrorCatalog.translate(provider: 'whatsapp', error: "#{code}: #{title}")]
    end
  end

  def titles = @titles ||= findings.transform_values(&:title).merge(NONE => NONE_TITLE)
end
