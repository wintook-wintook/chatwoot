# frozen_string_literal: true

# Venta en ruta › Flotilla (Catálogos › Rutas y flotilla › Camiones y Choferes). Sin catálogo aparte: un camión es un
# equipo de tu empresa (de una organización de uso interno) marcado como de reparto (customer_assets.delivery_vehicle,
# de cualquier tipo); un chofer es un contacto de tu empresa con custom_attributes['puesto'] = 'chofer'. Así el taller
# interno, los viáticos y el reparto usan el mismo camión.
module RouteSales::Fleet
  DRIVER = 'chofer'

  module_function

  def internal_ids(account) = account.internal_org_ids.presence || [0]

  def internal_assets(account)
    account.customer_assets.active.where(organization_id: internal_ids(account)).includes(:equipment_type, :default_driver)
  end

  def trucks(account) = internal_assets(account).where(delivery_vehicle: true).order(:name)

  # Equipos de tu empresa que aún no son de reparto («Usar un equipo que ya tengo»).
  def available(account) = internal_assets(account).where(delivery_vehicle: false).order(:name)

  def set_delivery!(account, asset_id, on)
    asset = internal_assets(account).find(asset_id)
    asset.update!(delivery_vehicle: on)
    asset
  end

  def drivers(account)
    account.contacts.where(organization_id: internal_ids(account))
           .where("contacts.custom_attributes ->> 'puesto' = ?", DRIVER).order(:name)
  end

  # El primer contacto de tu empresa es el dueño de los camiones (un equipo siempre tiene contacto).
  def owner_contact(account)
    org = account.organizations.internal_use.ordered.first
    raise ArgumentError, I18n.t('route_sales.errors.no_internal_org') unless org

    account.contacts.where(organization_id: org.id).order(:id).first ||
      account.contacts.create!(name: org.name, organization_id: org.id)
  end

  def create_truck!(account, attrs)
    type = EquipmentType.where(account_id: account.id).find(attrs[:equipment_type_id])
    contact = owner_contact(account)
    CustomerAsset.create!(account: account, contact: contact, organization_id: contact.organization_id, equipment_type: type,
                          delivery_vehicle: true,
                          name: attrs[:name].presence || type.name, identifier: attrs[:identifier],
                          brand: attrs[:brand], model: attrs[:model], default_driver_id: attrs[:default_driver_id].presence)
  end

  def create_driver!(account, attrs)
    org_id = account.internal_org_ids.first
    raise ArgumentError, I18n.t('route_sales.errors.no_internal_org') unless org_id

    phone = phone(attrs[:phone_number])
    existing = phone && account.contacts.find_by(phone_number: phone)
    return make_driver!(existing, org_id) if existing

    account.contacts.create!(name: attrs[:name], phone_number: phone, organization_id: org_id,
                             custom_attributes: { 'puesto' => DRIVER })
  end

  # Ese WhatsApp ya es un contacto: si no es de un cliente (sin empresa o de la tuya), se vuelve chofer; si es de un
  # cliente, no se le cambia la empresa y se avisa.
  def make_driver!(contact, org_id)
    if contact.organization_id.present? && contact.account.internal_org_ids.exclude?(contact.organization_id)
      raise ArgumentError, I18n.t('route_sales.errors.phone_taken', name: contact.name)
    end

    contact.update!(organization_id: org_id, custom_attributes: contact.custom_attributes.to_h.merge('puesto' => DRIVER))
    contact
  end

  # «312 118 6229» → «+523121186229»: 10 dígitos = México; con lada de país se respeta (con o sin «+»).
  def phone(raw)
    digits = raw.to_s.gsub(/\D/, '')
    return if digits.blank?
    return "+#{digits}" if raw.to_s.strip.start_with?('+')
    return "+52#{digits}" if digits.length == 10
    return "+52#{digits.last(10)}" if digits.length == 13 && digits.start_with?('521')

    "+#{digits}"
  end
end
