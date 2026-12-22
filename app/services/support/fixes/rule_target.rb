# B1 (docs/agente_soporte_plan.md §10.2, F22): una regla de Tickets asigna a una persona o un equipo que ya no existe
# (F18). La persona elige a quién asigna ahora, entre los de la cuenta. Solo el Administrador; se puede deshacer.
# Se guarda el nombre, como lo guarda la pantalla de reglas (Cases::RuleEngineService busca por nombre o id).
class Support::Fixes::RuleTarget < Support::Fixes::Base
  def allowed? = grant.admin? && rule.present?
  def needed? = action.present? && missing?(action)
  def reversible? = true
  def question = team? ? '¿A qué equipo asigna ahora?' : '¿A quién asigna ahora?'
  def done = "Listo: la regla «#{rule.name}» ya asigna a «#{chosen&.name}»."

  def options = candidates.map { |record| [record.id, record.name] }

  def preview
    { what: "Cambiar a quién asigna la regla «#{rule.name}»",
      change: "#{team? ? 'Equipo' : 'Persona'} «#{action['value']}» (ya no existe) → el que elijas", reversible: true }
  end

  def apply!
    before = rule.actions.deep_dup
    actions = rule.actions.deep_dup
    actions[index]['value'] = chosen.name
    rule.update!(actions: actions)
    { before: { 'actions' => before }, after: { 'actions' => rule.reload.actions } }
  end

  # Solo si la regla sigue como la dejó el arreglo (si alguien la cambió después, se respeta).
  def undo!(before:, after:)
    raise ArgumentError, 'La regla cambió después del arreglo: cámbiala a mano.' unless rule.actions == after['actions']

    rule.update!(actions: before['actions'])
  end

  private

  def rule = @rule ||= account.case_rules.find_by(id: params['rule_id'])
  def index = params['index'].to_i
  def action = (item = Array(rule&.actions)[index]) && Support::Checks::Rules::Tickets::ASSIGN.include?(item['type']) ? item : nil
  def team? = params['type'] == 'assign_team'
  def candidates = team? ? account.teams.order(:name) : account.users.order(:name)
  def chosen = choice && candidates.find_by(id: choice)

  def missing?(item)
    value = item['value'].to_s
    scope = item['type'] == 'assign_team' ? account.teams : account.users
    !(scope.find_by(name: value) || scope.find_by(id: value[/\A\d+\z/]))
  end
end
