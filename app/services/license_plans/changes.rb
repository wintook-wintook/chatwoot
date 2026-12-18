# frozen_string_literal: true

# Bitácora de los planes (LicensePlan): arma el texto de lo que cambió, en palabras del Súper Administrador.
#   LicensePlans::Changes.new(plan).summary → «agregó Encuestas; usuarios 2 → 3»  (después de guardar, con saved_changes)
class LicensePlans::Changes
  LABELS = { 'name' => 'nombre', 'users_included' => 'usuarios incluidos', 'trial_days' => 'días de prueba',
             'extra_users' => 'usuarios extra', 'offer_from' => 'oferta desde', 'offer_until' => 'oferta hasta',
             'notes' => 'notas', 'period' => 'periodo', 'currency' => 'moneda' }.freeze

  def initialize(plan)
    @plan = plan
    @changes = plan.saved_changes.except('updated_at', 'created_at', 'id', 'key')
  end

  def summary
    parts = modules_parts + status_parts + price_parts + next_plan_parts + limit_parts + simple_parts
    parts.compact_blank.join('; ').presence || 'sin cambios'
  end

  def details = @changes

  private

  def modules_parts
    before, after = @changes['modules'] || (return [])
    added = Array(after) - Array(before)
    removed = Array(before) - Array(after)
    [("agregó #{names(added)}" if added.any?), ("quitó #{names(removed)}" if removed.any?)]
  end

  def status_parts
    parts = []
    parts << (@plan.discontinued? ? 'lo descontinuó' : 'lo puso a la venta') if @changes.key?('status')
    if @changes.key?('default_for_new')
      parts << (@plan.default_for_new ? 'lo hizo el plan para cuentas nuevas' : 'ya no es el plan para cuentas nuevas')
    end
    parts
  end

  def price_parts
    return [] unless @changes.key?('free') || @changes.key?('price_cents')
    return ['ahora es sin costo (cortesía)'] if @plan.free

    ["precio #{money(@changes.dig('price_cents', 0))} → #{money(@plan.price_cents)}"]
  end

  def next_plan_parts
    return [] unless @changes.key?('next_plan_id')

    ["al terminar la prueba pasa a #{@plan.next_plan&.name || 'ninguno'}"]
  end

  def limit_parts
    before, after = @changes['limits'] || (return [])
    LicensePlan::LIMIT_KEYS.filter_map do |key|
      from = before.to_h[key]
      to = after.to_h[key]
      "#{key} #{from || 'sin límite'} → #{to || 'sin límite'}" if from != to
    end
  end

  def simple_parts
    LABELS.filter_map do |attr, label|
      next unless @changes.key?(attr)

      from, to = @changes[attr]
      attr == 'notes' ? 'cambió las notas' : "#{label} #{show(from)} → #{show(to)}"
    end
  end

  def names(keys) = LicensePlan.module_list(keys)

  def money(cents) = cents.nil? ? 'sin precio' : format('$%.2f', cents / 100.0)

  def show(value)
    case value
    when nil, '' then '—'
    when true then 'sí'
    when false then 'no'
    else value.to_s
    end
  end
end
