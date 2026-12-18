# frozen_string_literal: true

# CrmZeus — país, estado y ciudad de Wintook a partir de sus nombres (lo que mandan CRMZeus o el ERP). Sin acentos ni
# mayúsculas; con países o estados repetidos se prueban todos hasta encontrar la ciudad. Si la ciudad no existe se arma
# (con su estado y país si tampoco están) SIN guardar: quien llama la guarda dentro de su transacción, antes que el
# domicilio (`city.save!` guarda también el estado y el país nuevos). Lo usan Crmzeus::IncomingCustomer (E5) y
# Crm::Sync::CustomerWriter (S3).
#
#   city, created = Crm::Locations.city(account, city: 'Zacoalco', state: 'Jalisco', country: 'México')
module Crm::Locations
  DEFAULT_COUNTRY = 'México'
  UNKNOWN_STATE = 'Por definir' # master2 (addOrgAddress) usa lo mismo

  module_function

  # → [CrmCity (guardada o nueva), true si es nueva]; [nil, false] sin nombre de ciudad.
  def city(account, city:, state: nil, country: nil)
    city = clean(city)
    return [nil, false] if city.nil?

    state, country = with_defaults(state, country)
    states = states_named(account, state, country)
    found = states.lazy.filter_map { |item| find_by_name(item.cities, city) }.first
    return [found, false] if found

    parent = states.first || new_state(account, state, country)
    [parent.cities.build(account: account, name: city.first(50)), true]
  end

  def with_defaults(state, country) = [clean(state) || UNKNOWN_STATE, clean(country) || DEFAULT_COUNTRY]

  def states_named(account, state, country)
    all_by_name(account_countries(account), country).flat_map { |item| all_by_name(item.states, state) }
  end

  def new_state(account, state, country)
    parent = find_by_name(account_countries(account), country) || CrmCountry.new(account: account, name: country.first(50))
    parent.states.build(account: account, name: state.first(50))
  end

  def account_countries(account) = CrmCountry.where(account_id: account.id)

  def find_by_name(records, name) = all_by_name(records, name).first

  def all_by_name(records, name)
    wanted = Crmzeus::CatalogMatcher.normalize(name)
    return [] if wanted.blank?

    records.select { |record| Crmzeus::CatalogMatcher.normalize(record.name) == wanted }
  end

  def clean(value) = value.to_s.squish.presence
end
