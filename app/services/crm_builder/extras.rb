# frozen_string_literal: true

# Plan-Constructor-CRM (2026-12-09) — las piezas de catálogo (CrmBuilder::ExtraPieces) en el plano, el antes y el
# después, «Construir» y «Deshacer», y los datos de ejemplo:
#
#   examples   true = al construir deja UN ejemplo para aprender viéndolo: el contacto «Cliente de ejemplo» de la
#              «Empresa de ejemplo» con un caso en su primer proceso (con el primer producto o servicio del plano).
#              Se borran con «Deshacer» o a mano.
module CrmBuilder::Extras
  PIECES = CrmBuilder::ExtraPieces::PIECES
  KEYS = PIECES.keys.freeze
  EXAMPLE_CONTACT = 'Cliente de ejemplo'
  EXAMPLE_ORG = 'Empresa de ejemplo'

  module_function

  # Las listas limpias (sin repetidos por nombre) y examples.
  def normalize(raw)
    lists = KEYS.index_with do |key|
      piece = PIECES[key]
      Array(raw[key]).filter_map { |row| piece[:clean].call(row) }.uniq { |row| piece[:name].call(row).to_s.downcase }.first(piece[:max])
    end
    lists.merge('examples' => ActiveModel::Type::Boolean.new.cast(raw['examples']) == true)
  end

  def snapshot(account)
    KEYS.index_with { |key| PIECES[key][:have].call(account) }
        .merge('example' => account.contacts.exists?(name: EXAMPLE_CONTACT))
  end

  def required_modules(now, plan)
    KEYS.filter_map { |key| PIECES[key][:module] if PIECES[key][:module] && fresh(now, plan, key).any? }.index_with { true }
  end

  # Lo que «Construir» haría; lo que ya tiene (por nombre) va a kept.
  def changes(now, plan)
    KEYS.flat_map do |key|
      piece = PIECES[key]
      have = Array(now[key]).map { |n| n.to_s.downcase }
      Array(plan[key]).filter_map do |row|
        name = piece[:name].call(row)
        next yield(key, name) if have.include?(name.to_s.downcase)

        { 'area' => 'extras', 'action' => 'add', 'piece' => key, 'row' => row, 'name' => name, 'label' => piece[:label].call(row) }
      end
    end
  end

  def fresh(now, plan, key)
    have = Array(now[key]).map { |n| n.to_s.downcase }
    Array(plan[key]).reject { |row| have.include?(PIECES[key][:name].call(row).to_s.downcase) }
  end

  def example_change(now, plan)
    return [] unless plan['examples'] && !now['example']

    with_case = Array(now['case_types']).any? || Array(plan['case_types']).any?
    [{ 'area' => 'examples', 'action' => 'add', 'name' => EXAMPLE_CONTACT,
       'label' => "Un ejemplo para aprender: «#{EXAMPLE_CONTACT}» de «#{EXAMPLE_ORG}»#{' con un caso abierto' if with_case} " \
                  '(lo borras cuando quieras)' }]
  end

  # → { 'products' => [ids], … }; lo que no se pudo va a skipped.
  def apply!(account, user, list, result)
    ids = Hash.new { |h, k| h[k] = [] }
    list.each do |change|
      record = ActiveRecord::Base.transaction(requires_new: true) { PIECES[change['piece']][:create].call(account, user, change['row']) }
      ids[change['piece']] << record.id if record
      result['done'] << change['label']
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique, ArgumentError => e
      result['skipped'] << "#{change['label']}: #{e.message.first(150)}"
    end
    ids.to_h
  end

  # El ejemplo: contacto, su empresa y un caso en el primer proceso comercial (o el primero que haya).
  def apply_example!(account, user, result)
    org = account.organizations.create!(name: EXAMPLE_ORG)
    contact = account.contacts.create!(name: EXAMPLE_CONTACT, organization: org, email: "ejemplo+#{account.id}@example.com")
    ticket = example_case(account, contact, user)
    result['done'] << "Ejemplo: «#{EXAMPLE_CONTACT}»#{" con el caso «#{ticket.title}»" if ticket}"
    { 'contact_id' => contact.id, 'organization_id' => org.id, 'case_id' => ticket&.id }
  end

  def example_case(account, contact, user)
    types = account.case_types.where(retired_at: nil).order(:position, :id).to_a
    type = types.find(&:class_commercial?) || types.first
    return nil unless type

    item = account.catalog_items.order(:id).first
    CaseTicket.create!(account: account, contact: contact, case_type: type, assignee_id: user&.id,
                       title: item ? "Ejemplo: #{item.name}" : 'Caso de ejemplo')
  end
end
