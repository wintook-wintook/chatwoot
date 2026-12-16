# frozen_string_literal: true

# La revisión antes de lanzar (TrackingCampaigns::Motor2Check) — las reglas de envío de la campaña (de su bandeja o
# cambiadas para ella, TrackingCampaigns::SendRules) y, con lista de contactos, cuántos se omiten por el descanso.
module TrackingCampaigns::Motor2SendRulesCheck
  private

  def send_rules
    return nil unless TrackingCampaigns::SendRules.applies?(@campaign.inbox)

    resting = resting_count
    text = "Reglas de envío: #{TrackingCampaigns::SendRules.summary(@campaign)}."
    text += " #{resting} contacto(s) no la recibirán porque otra campaña les escribió hace poco." if resting.to_i.positive?
    item(:send_rules, resting.to_i.positive? ? 'warning' : 'ok', text)
  end

  def resting_count
    ids = Array(@campaign.audience.to_h['contact_ids']).map(&:to_i).first(5000)
    days = @brief['rest_days'].to_i
    return nil if ids.empty? || !days.positive?

    TrackingCampaigns::Enroll.recent_sends(@campaign, days).where(contact_id: ids).distinct.count(:contact_id)
  end
end
