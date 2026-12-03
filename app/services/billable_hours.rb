# frozen_string_literal: true

# Plan-Organizador-Sectores F1.3 «Horas cobrables» (C-HORAS-COBR, capacidad :billable_hours). Cada tiempo dedicado
# dice cómo se cobra (case_time_entries.billing y task_reports.billing):
#   included   entra en la póliza (lo descuenta Contracts::Included; nulo cuenta igual)
#   billable   se le cobra aparte, con su tarifa
#   internal   no se cobra ni descuenta (trabajo interno)
# Por omisión (al registrarlo): «póliza» si el cliente tiene un contrato activo con horas incluidas; si no,
# «cobrable». Sin cliente: «interno».
# 2026-12-03: es de base, pero solo aplica donde hay qué cobrar (applies_to?): el cliente tiene tarifa por hora, o la
# cuenta eligió un producto de tarifa, o el cliente tiene póliza con horas. Si no, no se pregunta ni se marca nada (la
# tienda que no cobra por hora no ve nada). «Horas por cobrar» sale en el menú cuando la cuenta ya lo usa (in_use?).
# Tarifa: la de la organización (organizations.hourly_rate) o, si no, el precio del producto del catálogo que eligió
# la cuenta (accounts.custom_attributes['kontrolya']['billable_item_id']).
module BillableHours
  KINDS = %w[included billable internal].freeze

  module_function

  def on?(account) = account.capability?(:billable_hours)

  def normalize(value) = KINDS.include?(value.to_s) ? value.to_s : nil

  # Cómo se cobra por omisión lo que se le trabaja a este cliente (nil: aquí no se cobra por hora).
  def default_for(account, contact_id, organization_id)
    return unless applies_to?(account, contact_id, organization_id)
    return 'internal' if contact_id.blank? && organization_id.blank?

    hours_policy?(account, contact_id, organization_id) ? 'included' : 'billable'
  end

  # Se pregunta cómo se cobra: el cliente tiene tarifa (o la cuenta, producto de tarifa) o póliza con horas. Sin
  # cliente, solo si la cuenta ya cobra por hora (para marcarlo interno).
  def applies_to?(account, contact_id, organization_id)
    return false unless on?(account)
    return in_use?(account) if contact_id.blank? && organization_id.blank?

    item_id(account).present? || client_rate?(account, contact_id, organization_id) ||
      hours_policy?(account, contact_id, organization_id)
  end

  # La cuenta ya cobra por hora: producto de tarifa, algún cliente con tarifa o alguna póliza con horas.
  def in_use?(account)
    return false unless on?(account)

    item_id(account).present? || account.organizations.where('hourly_rate > 0').exists? || hours_contracts?(account)
  end

  def client_rate?(account, contact_id, organization_id)
    org = organization_id.present? ? account.organizations.find_by(id: organization_id) : nil
    org ||= account.contacts.find_by(id: contact_id)&.organization if contact_id.present?
    org&.hourly_rate.to_d.positive?
  end

  def hours_contracts?(account)
    return false unless account.capability?(:included)

    account.contracts.active.includes(:contract_type).any? { |contract| contract.included_plan&.dig('kind') == 'hours' }
  end

  def hours_policy?(account, contact_id, organization_id)
    return false unless account.capability?(:included)

    Contracts::Included.of_customer(account.contracts.active.includes(:contract_type), contact_id, organization_id)
                       .any? { |contract| contract.included_plan&.dig('kind') == 'hours' }
  end

  def item_id(account) = account.custom_attributes.to_h.dig(Kontrolya::Capabilities::KEY, 'billable_item_id')

  def item(account)
    id = item_id(account)
    id.present? ? account.catalog_items.find_by(id: id) : nil
  end

  # Tarifa por hora del cliente (sin impuestos, como el precio del catálogo).
  def rate(account, organization)
    organization&.hourly_rate.presence&.to_d || item(account)&.price&.to_d || BigDecimal('0')
  end

  def save_item!(account, item_id)
    item = item_id.present? ? account.catalog_items.find(item_id) : nil
    data = account.custom_attributes.to_h[Kontrolya::Capabilities::KEY].to_h.merge('billable_item_id' => item&.id)
    account.update!(custom_attributes: account.custom_attributes.to_h.merge(Kontrolya::Capabilities::KEY => data))
    item
  end
end
