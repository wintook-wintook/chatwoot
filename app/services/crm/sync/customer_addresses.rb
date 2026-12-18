# frozen_string_literal: true

# CrmZeus S3 — domicilios del cliente leídos del ERP (master2 addOrgAddress): el fiscal (CTIPODIRECCION 0) es el
# domicilio principal de la organización; los de envío, sus consignatarios. Cada uno queda ligado por su id del ERP. El
# ERP pisa a Wintook, salvo calle y ciudad vacías, que no borran las de Wintook (son obligatorias si está ligado a
# CRMZeus). País, estado y ciudad se buscan por nombre y, si faltan, se agregan (Crm::Locations). Los consignatarios que
# ya no están en el ERP no se borran.
class Crm::Sync::CustomerAddresses
  TEXT_FIELDS = { 'exterior_number' => 10, 'interior_number' => 10, 'neighborhood' => 100, 'town' => 100, 'postal_code' => 10,
                  'phone' => 35, 'phone2' => 35, 'email' => nil }.freeze

  def initialize(organization, notes)
    @organization = organization
    @notes = notes
  end

  def save!(rows)
    rows = Array(rows)
    primary = rows.find { |row| row['primary'] }
    save_address!(primary, primary: true) if primary
    rows.reject { |row| row.equal?(primary) }.each { |row| save_address!(row, primary: false) }
  end

  private

  attr_reader :organization

  def save_address!(row, primary:)
    address = find(row, primary)
    assign(address, row)
    address.tax_id = organization.tax_id if primary
    address.consignee_name ||= consignee_name(row) unless primary
    address.save!
  end

  def find(row, primary)
    addresses = organization.addresses
    addresses.find_by(erp_id: row['erp_id'].to_s) || (primary && addresses.find_by(is_primary: true)) ||
      addresses.build(account: organization.account, is_primary: primary)
  end

  def assign(address, row)
    TEXT_FIELDS.each { |field, max| address[field] = clean(row[field], max) }
    address.street = clean(row['street'], 100) || address.street
    address.erp_id = row['erp_id'].to_s
    address.erp_synced_at = Time.current
    assign_city(address, row)
  end

  def assign_city(address, row)
    city, created = Crm::Locations.city(organization.account, city: row['city'], state: row['state'], country: row['country'])
    return unless city

    if created
      city.save!
      @notes << "se agregó la ciudad «#{[city.name, city.state.name, city.state.country.name].join(', ')}»"
    end
    address.city = city
  end

  def consignee_name(row)
    [clean(row['street'], nil), clean(row['exterior_number'], nil)].compact.join(' ').presence&.first(100) || organization.name
  end

  def clean(value, max)
    text = value.to_s.squish.presence
    max && text ? text.first(max) : text
  end
end
