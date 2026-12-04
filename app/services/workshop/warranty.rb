# Plan-Servicio-Taller-Equipos T8 — garantía por trabajo:
#   · al entregar (Entregado) la orden guarda su garantía con los meses y el uso de su tipo de caso
#     (field_settings 'warranty_months' / 'warranty_usage'): hasta qué fecha y hasta qué lectura;
#   · al recibir otra vez el mismo equipo, si la última orden entregada sigue en garantía, la nueva se marca como
#     garantía de aquella (metadata 'warranty_of') y cuenta como retrabajo en el Dashboard de Órdenes.
#
#   Workshop::Warranty.stamp!(order)                    → la garantía guardada (o nil sin meses ni uso)
#   Workshop::Warranty.claim_for(asset, meter_value)    → la orden en garantía o nil
module Workshop::Warranty
  module_function

  def stamp!(order)
    settings = order.case_type&.field_settings.to_h
    warranty = terms(settings['warranty_months'].to_i, settings['warranty_usage'].to_i, order.customer_asset&.meter_value)
    return if warranty.empty?

    order.update_columns(metadata: order.metadata.to_h.merge('warranty' => warranty), updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    warranty
  end

  def terms(months, usage, reading)
    by_date = months.positive? ? { 'months' => months, 'until_on' => (Date.current + months.months).iso8601 } : {}
    by_usage = usage.positive? ? { 'usage' => usage, 'until_usage' => reading && (reading + usage).to_f }.compact : {}
    by_date.merge(by_usage)
  end

  def claim_for(asset, meter_value = nil)
    return if asset.nil?

    last = asset.case_tickets.where(status: :closed).where("metadata ? 'warranty'").order(closed_at: :desc, id: :desc).first
    last if last && valid?(last.warranty, meter_value)
  end

  def valid?(warranty, meter_value)
    by_date = warranty['until_on'].blank? || Date.parse(warranty['until_on']) >= Date.current
    by_usage = warranty['until_usage'].blank? || meter_value.blank? || meter_value.to_d <= warranty['until_usage'].to_d
    by_date && by_usage
  end
end
