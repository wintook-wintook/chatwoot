# frozen_string_literal: true

# Plan-Constructor-CRM — la pieza «Tipos de cita» (Plan-Agenda-Citas): el Constructor arma los tipos de cita con sus
# servicios (por nombre, de su catálogo) y quién atiende (por nombre, de su equipo). Con «página de reservas» (public) el
# tipo sale en /reservar y se prende el módulo Agenda avanzada; sin ella, el módulo no se toca. Solo agrega: un tipo que
# ya existe (mismo nombre) se queda como está.
#
#   en el plano  appointment_types [{ name, minutes, modality, services: [], hosts: [], customer_chooses, public }]
module CrmBuilder::Appointments
  MAX = 8
  MODULE = 'booking_pro'
  MODALITY_WORDS = { 'call' => 'por llamada', 'video' => 'por videollamada', 'on_site' => 'a domicilio' }.freeze

  module_function

  def normalize(raw)
    list = Array(raw).filter_map do |row|
      row = row.to_h.stringify_keys
      name = row['name'].to_s.squish.first(80)
      next if name.blank?

      { 'name' => name, 'minutes' => minutes(row['minutes']), 'modality' => modality(row['modality']),
        'services' => CrmBuilder::Plan.labels(row['services'], 30, 120), 'hosts' => CrmBuilder::Plan.labels(row['hosts'], 10),
        'customer_chooses' => cast(row['customer_chooses']), 'public' => cast(row['public']) }
    end
    list.uniq { |row| row['name'].downcase }.first(MAX)
  end

  def minutes(value) = value.to_i.positive? ? value.to_i.clamp(5, 720) : 60

  def modality(value) = value.to_s.presence_in(AppointmentType::MODALITIES) || 'in_person'

  def cast(value) = ActiveModel::Type::Boolean.new.cast(value) || false

  def snapshot(account) = AppointmentType.where(account_id: account.id).active.ordered.pluck(:name).map { |name| { 'name' => name } }

  # Los nuevos con página de reservas necesitan Agenda avanzada.
  def requires_module?(now, plan) = fresh(now, plan).any? { |row| row['public'] }

  def fresh(now, plan)
    have = Array(now['appointment_types']).map { |t| t['name'].downcase }
    Array(plan['appointment_types']).reject { |row| have.include?(row['name'].downcase) }
  end

  def label(row)
    extras = [row['services'].any? ? 'dura lo de sus servicios' : "#{row['minutes']} min", MODALITY_WORDS[row['modality']],
              ("con #{row['hosts'].join(', ')}" if row['hosts'].any?), ('con página de reservas' if row['public'])].compact
    "Tipo de cita «#{row['name']}» (#{extras.join(', ')})"
  end

  # Lo crea con lo que encuentre; lo que no encuentra (un servicio o una persona con otro nombre) se avisa en «missing».
  def create!(account, row)
    services = find_all(row['services']) { |name| service(account, name) }
    hosts = find_all(row['hosts']) { |name| host(account, name) }
    type = AppointmentType.create!(attributes(account, row, services[:found]))
    hosts[:found].each { |user_id| type.appointment_type_hosts.create!(user_id: user_id) }
    [type, services[:missing] + hosts[:missing]]
  end

  def attributes(account, row, service_ids)
    row.slice('name', 'minutes', 'modality', 'customer_chooses', 'public')
       .merge('account' => account, 'catalog_item_ids' => service_ids, 'duration_mode' => service_ids.any? ? 'services' : 'fixed',
              'position' => AppointmentType.where(account_id: account.id).maximum(:position).to_i + 1)
  end

  def find_all(names)
    found = []
    missing = []
    Array(names).each { |name| (id = yield(name)) ? found << id : missing << name }
    { found: found.uniq, missing: missing }
  end

  # Un servicio del catálogo: el nombre exacto o, si solo hay uno que lo contenga, ese.
  def service(account, name)
    scope = CatalogItem.where(account_id: account.id, kind: 'service', active: true)
    exact = scope.where('LOWER(name) = ?', name.downcase).pick(:id)
    return exact if exact

    like = scope.where('name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(name)}%").limit(2).pluck(:id)
    like.first if like.one?
  end

  # Alguien del equipo: nombre completo o el primer nombre si solo hay uno así.
  def host(account, name)
    users = account.users.to_a
    exact = users.find { |u| u.name.to_s.casecmp?(name) }
    return exact.id if exact

    first = users.select { |u| u.name.to_s.split.first.to_s.casecmp?(name.split.first.to_s) }
    first.first.id if first.one?
  end
end
