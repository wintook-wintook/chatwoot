# frozen_string_literal: true

# Campaña con Vendedor IA — los toques que TrackingCampaigns::SendGate dejó en espera: fuera de horario (hours), tope
# de envíos del día (daily_cap) o ya recibió otra campaña hace menos de 24 h (frequency). Para que la pantalla diga
# «4 en espera hasta hoy 18:07» y no parezca que no salió; «Mandar ya» (solo administradores) adelanta los de
# frecuencia una vez: SKIP en su motor2_state y SendGate no revisa la frecuencia para ese seguimiento.
#
# En espera = por salir, con send_wait y su scheduled_for es la hora a la que lo corrió SendGate (send_wait_until).
# Al salir el toque, Motor2::CampaignSendHook quita esas marcas.
#
#   TrackingCampaigns::SendWaits.new(campaign).summary   → [{ reason:, count:, until: }]
#   TrackingCampaigns::SendWaits.new(campaign).scope     → los seguimientos en espera (grupo «held» de Motor2Results)
#   TrackingCampaigns::SendWaits.new(campaign).send_now! → cuántos se adelantaron
class TrackingCampaigns::SendWaits
  REASONS = %w[frequency daily_cap hours].freeze
  SKIP = 'skip_frequency'
  STATE_KEYS = ['send_wait', 'send_wait_until', SKIP].freeze
  REASON_SQL = Arel.sql("contact_trackings.motor2_state->>'send_wait'")

  # Deja un seguimiento «en espera» con su motivo hasta `time`.
  def self.mark!(tracking, reason, time)
    state = tracking.motor2_state.to_h.merge('send_wait' => reason, 'send_wait_until' => time.to_i)
    tracking.update_columns(motor2_state: state) # rubocop:disable Rails/SkipsModelValidations
  end

  def initialize(campaign, now: Time.current)
    @campaign = campaign
    @now = now
  end

  def scope
    ContactTracking.where(tracking_campaign_id: @campaign.id, status: %w[pending scheduled])
                   .where('contact_trackings.scheduled_for > ?', @now)
                   .where("#{REASON_SQL} IN (?)", REASONS)
                   .where("(contact_trackings.motor2_state->>'send_wait_until')::bigint = " \
                          'FLOOR(EXTRACT(EPOCH FROM contact_trackings.scheduled_for))::bigint')
  end

  def summary
    rows = scope.group(REASON_SQL).pluck(REASON_SQL, Arel.sql('COUNT(*)'), Arel.sql('MAX(contact_trackings.scheduled_for)'))
    rows.map { |reason, count, last| { reason: reason, count: count, until: last&.iso8601 } }
        .sort_by { |row| REASONS.index(row[:reason]) }
  end

  # Solo con la campaña en curso. Si al salir cae fuera de horario o del tope, SendGate lo vuelve a acomodar.
  def send_now!
    return 0 unless @campaign.status == 'running'

    held = scope.where("#{REASON_SQL} = 'frequency'").to_a
    held.each do |tracking|
      state = tracking.motor2_state.to_h.except('send_wait', 'send_wait_until').merge(SKIP => true)
      tracking.update_columns(scheduled_for: @now, motor2_state: state, updated_at: @now) # rubocop:disable Rails/SkipsModelValidations
      ContactTrackingJob.perform_later(tracking.id) unless TrackingDispatch.enabled_for?(tracking.account_id)
    end
    held.size
  end
end
