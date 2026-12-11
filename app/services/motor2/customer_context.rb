# frozen_string_literal: true

# Motor 2.0 — «Atención a clientes»: lo que Kontrolya ya sabe de quien escribe, para no preguntarle lo
# que ya se sabe (Motor2::Skills::Identity lo pone en la memoria del agente):
#   - su empresa y si es cliente o prospecto;
#   - los sistemas que usa (los Servicios afectados de los casos de su empresa, los más frecuentes);
#   - sus casos abiertos (solo los suyos) y los contratos vigentes de su empresa;
#   - sus equipos en el taller (Plan-Servicio-Taller-Equipos T7): en qué etapa van, la fecha promesa y qué refacción se
#     espera, también los ya listos para entregar («¿ya está mi carro?»).
#   - los casos abiertos de su empresa que no tienen contacto (2026-12-07): solo como información; no son suyos.
# Solo es contexto para ayudar: el agente no da datos de la cuenta (montos, facturas, casos de otros).
module Motor2::CustomerContext
  MAX = 3

  module_function

  def lines(contact)
    return [] unless contact

    [company_line(contact.organization), related_line(contact), systems_line(contact), cases_line(contact), company_cases_line(contact),
     contracts_line(contact), workshop_line(contact)].compact
  end

  # Los sistemas que usa su empresa (o él, si no tiene empresa), del más frecuente al menos.
  def systems(contact)
    return [] unless contact

    ids = contact.organization ? contact.organization.contacts.pluck(:id) : [contact.id]
    counts = CaseTicket.where(account_id: contact.account_id, contact_id: ids).where.not(affected_service_id: nil)
                       .group(:affected_service_id).count.sort_by { |_, n| -n }.first(MAX).map(&:first)
    names = CaseService.where(id: counts).index_by(&:id)
    counts.filter_map { |id| names[id]&.name }
  end

  # Trabaja con varias empresas (2026-12-09): si no queda claro de cuál habla, se le pregunta una vez.
  def related_line(contact)
    others = contact.related_organizations_text
    return nil if others.blank?

    "TAMBIÉN TRABAJA CON: #{others}. Si en lo que pide no queda claro de cuál empresa es (su caso, su cotización, su " \
      'equipo), pregúntale una vez de cuál.'
  end

  def company_line(org)
    return nil unless org

    "SU EMPRESA: #{org.name} (#{org.customer? ? 'cliente' : 'prospecto'})"
  end

  def systems_line(contact)
    list = systems(contact)
    "SISTEMAS QUE USA (por sus casos): #{list.join(', ')}" if list.any?
  end

  def cases_line(contact)
    open = CaseTicket.where(account_id: contact.account_id, contact_id: contact.id).where.not(status: CaseTicket::CLOSED_STATUSES)
                     .order(created_at: :desc).limit(MAX)
    return nil if open.empty?

    "SUS CASOS ABIERTOS: #{open.map { |t| "#{t.try(:folio) || t.id} «#{t.title.to_s.first(60)}» (#{t.status})" }.join('; ')}"
  end

  # Los de su empresa sin contacto (dados de alta desde la organización): que el agente sepa que existen.
  def company_cases_line(contact)
    return nil unless contact.organization_id

    open = CaseTicket.where(account_id: contact.account_id, organization_id: contact.organization_id, contact_id: nil)
                     .where.not(origin: :internal).where.not(status: CaseTicket::CLOSED_STATUSES).order(created_at: :desc).limit(MAX)
    return nil if open.empty?

    list = open.map { |t| "#{t.try(:folio) || t.id} «#{t.title.to_s.first(60)}» (#{t.status})" }.join('; ')
    "CASOS DE SU EMPRESA (sin contacto; no son suyos, solo para saber): #{list}"
  end

  def workshop_line(contact)
    orders = CaseTicket.where(account_id: contact.account_id, contact_id: contact.id).where.not(status: %w[closed cancelled])
                       .where.not(customer_asset_id: nil).includes(:case_type, :case_type_column, customer_asset: :equipment_type)
                       .order(created_at: :desc).limit(MAX).select(&:workshop?)
    return nil if orders.empty?

    "SUS EQUIPOS EN EL TALLER: #{orders.map { |o| workshop_text(o) }.join('; ')}"
  end

  def workshop_text(order)
    parts = Workshop::Parts.pending_text(order)
    promised = order.due_at && "fecha promesa #{order.due_at.in_time_zone.strftime('%d/%m %H:%M')}"
    details = [promised, parts.presence && "espera refacción: #{parts}"].compact.join(', ')
    "#{order.customer_asset.display_name} (#{order.folio}) va en «#{order.current_stage_column&.label || order.status}»" \
      "#{details.present? ? " — #{details}" : ''}"
  end

  def contracts_line(contact)
    scope = Contract.where(account_id: contact.account_id, status: :active)
    mine = scope.where(contact_id: contact.id)
    scope = contact.organization ? scope.where(organization_id: contact.organization_id).or(mine) : mine
    titles = scope.order(:id).limit(MAX).pluck(:title)
    "SUS CONTRATOS VIGENTES: #{titles.join('; ')}" if titles.any?
  end
end
