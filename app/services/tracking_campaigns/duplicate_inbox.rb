# La bandeja de la copia al duplicar una campaña 2.0. Sin inbox_id es la misma; con él, cambia de canal
# (lo del canal anterior queda guardado sin usarse y la revisión pide lo que falte).
# Regresa [inbox, error].
class TrackingCampaigns::DuplicateInbox
  def self.call(campaign, inbox_id)
    return [campaign.inbox, nil] if inbox_id.blank?

    inbox = TrackingCampaigns::Motor2Form.inboxes(campaign.account).find { |i| i.id == inbox_id.to_i }
    return [nil, 'Esa bandeja no sirve para campañas.'] unless inbox
    return [nil, 'Una lista subida solo se puede mandar por correo.'] if campaign.audience.to_h.dig('source', 'type') == 'list' && !inbox.email?

    [inbox, nil]
  end
end
