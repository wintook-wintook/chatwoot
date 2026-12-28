# Resultados de campañas para Dali (docs/dali_resultados_campanas_plan.md F1/F3): «¿cuáles pasan del 50% de efectividad?»,
# «¿cuántos no se entregaron de la 797 y por qué?». Solo lectura y con permiso de Campañas. Los números salen de
# TrackingCampaigns::DeliveryReport: los filtros, el orden y los porcentajes se hacen aquí, no los calcula el modelo.
#   Support::CampaignResults.new(account:, user:, grant:, zone:).all(minimum: 50)
#   …one('797')                      → sus números, los no entregados por motivo y qué hacer, los omitidos y lo que falta por salir
#   …failed_link('797', '131026')    → la liga a la lista en pantalla (D2: en el chat no van nombres ni teléfonos)
class Support::CampaignResults < Support::AccountFacts
  FEW = 10 # D4: con menos envíos, el porcentaje dice poco
  MEASURE = 'Porcentaje = contactos a los que les llegó (leído o no) entre los contactos con envío. Díselo así.'.freeze
  REPEAT_WARNING = 'A esos ya les falló el envío anterior y les puede volver a fallar: conviene decidir antes si pausar la campaña.'.freeze
  EMAIL_NOTE = 'El correo no confirma si llegó: no tiene porcentaje ni se compara con WhatsApp.'.freeze

  def all(minimum: nil)
    campaigns = visible.includes(:inbox).to_a
    rows = TrackingCampaigns::DeliveryReport.new(campaigns).rows
    measured, others = rows.partition { |row| row[:percent] }
    { campanas_en_total: campaigns.size, con_envios: rows.size, como_se_mide: MEASURE }
      .merge(measured_json(measured, minimum), others_json(others))
  end

  def one(value)
    campaign = find_one(visible, value, 'la campaña')
    row = TrackingCampaigns::DeliveryReport.new([campaign]).rows.first
    return { id: campaign.id, nombre: campaign.name, nota: 'Todavía no ha enviado a nadie.' } unless row

    json(row).merge(reach(campaign), estado: CAMPAIGN_STATUS[campaign.status], no_entregados_por_motivo: reasons(campaign, row),
                                     omitidos_por_motivo: skipped(campaign), por_salir: pending(campaign),
                                     como_se_mide: (row[:percent] ? MEASURE : EMAIL_NOTE)).compact
  end

  # nil: es del motor 1, que no tiene esa lista en pantalla. ArgumentError: ese motivo no está en la campaña.
  def failed_link(value, code = nil)
    campaign = find_one(visible, value, 'la campaña')
    return unless campaign.engine == '2'

    code = code.to_s.strip.presence
    known = failure_reasons(campaign).summary.pluck(:code) if code
    raise ArgumentError, "Ese motivo no está en esta campaña. Sus motivos: #{known.join(', ')}." if code && known.exclude?(code)

    "#{ENV.fetch('FRONTEND_URL', '')}/app/accounts/#{@account.id}/tracking-dashboard/campaigns2/#{campaign.id}?" \
      "#{{ group: 'send_failed', error: code }.compact.to_query}"
  end

  private

  def visible
    raise ArgumentError, 'Su rol no entra a Campañas: que lo pida al Administrador.' unless @grant.allowed?('campaigns')

    @account.tracking_campaigns.real.order(updated_at: :desc)
  end

  # «más de un 50%»: las que quedan justo en el mínimo van aparte, para no decidir por él.
  def measured_json(rows, minimum)
    rows = rows.sort_by { |row| [-row[:percent], -row[:sent]] }
    return { whatsapp: list(rows) } unless minimum

    above, rest = rows.partition { |row| row[:percent] > minimum }
    { minimo: minimum, whatsapp_con_envios: rows.size, whatsapp_arriba_del_minimo: list(above),
      whatsapp_justo_en_el_minimo: list(rest.take_while { |row| row[:percent] >= minimum }) }
  end

  def list(rows) = rows.map { |row| json(row) }

  def others_json(rows)
    return {} if rows.empty?

    { correo_y_otros: list(rows), nota_del_correo: EMAIL_NOTE }
  end

  def json(row)
    { id: row[:campaign].id, nombre: row[:campaign].name, enviados: row[:sent], entregados: row[:delivered], fallidos: row[:failed],
      porcentaje: row[:percent]&.round(1), aviso: ('muy pocos envíos' if row[:percent] && row[:sent] < FEW) }.compact
  end

  # Lo que se ve en Resultados (solo el Vendedor IA).
  def reach(campaign)
    return {} unless campaign.engine == '2'

    funnel, exits = TrackingCampaigns::Motor2Results.new(campaign).call.values_at(:funnel, :exits)
    { leidos: (funnel[:read] if campaign.inbox&.whatsapp?), dieron_clic: funnel[:clicked], contestaron: funnel[:replied],
      interesados: funnel[:interested], pidieron_no_recibir_mas: exits[:opted_out] }
  end

  def skipped(campaign)
    labels = Support::Checks::Campaigns.skip_labels
    campaign.entries.where(status: 'skipped').group(:reason).count.transform_keys { |reason| labels.fetch(reason.to_s, reason.to_s) }.presence
  end

  # Lo que falta por salir; avisa si va a los mismos a los que ya les falló el último envío.
  def pending(campaign)
    waiting = campaign.contact_trackings.where(status: %w[pending scheduled])
    return if (total = waiting.count).zero?

    failed = failed_before(campaign, waiting)
    { contactos: total, siguiente: (at(waiting.minimum(:scheduled_for)) unless campaign.status == 'paused'),
      en_pausa: (true if campaign.status == 'paused'), ya_les_fallo_el_anterior: (failed if failed.positive?),
      advertencia: (REPEAT_WARNING if failed.positive?) }.compact
  end

  def failed_before(campaign, waiting)
    last = TrackingDelivery.where(tracking_campaign_id: campaign.id, contact_tracking_id: waiting.select(:id))
                           .group(:contact_tracking_id).select('MAX(id)')
    TrackingDelivery.where(id: last, status: 'failed').count
  end

  def reasons(campaign, row)
    return if row[:channel] != 'whatsapp' || row[:failed].zero?

    list = campaign.engine == '2' ? failure_reasons(campaign).summary : old_reasons(campaign)
    list.map { |reason| { motivo: reason[:code], significa: reason[:title], que_hacer: reason[:action], contactos: reason[:count] }.compact }
  end

  def failure_reasons(campaign) = TrackingCampaigns::FailureReasons.new(TrackingCampaigns::Motor2Results.new(campaign).send_failed)

  # Motor 1: los motivos más comunes, los mismos de su tarjeta.
  def old_reasons(campaign)
    TrackingCampaigns::DeliveryStats.new([campaign.id]).call.fetch(campaign.id, {}).fetch(:failure_reasons, []).map do |reason|
      next reason.merge(code: 'none', title: TrackingCampaigns::FailureReasons::NONE_TITLE) if reason[:code].blank?

      found = Support::ErrorCatalog.translate(provider: 'whatsapp', error: "#{reason[:code]}: #{reason[:title]}")
      reason.merge(title: found.title, action: found.action)
    end
  end
end
