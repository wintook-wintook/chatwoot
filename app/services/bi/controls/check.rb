# frozen_string_literal: true

# Tablero de control — revisa UN indicador con control (Bi::Controls::RunJob): consulta su número con los permisos del
# dueño del tablero, saca el color (Bi::Controls::Evaluate), deja la bitácora (bi_indicator_checks) y, si se pone en
# amarillo o rojo, hace lo que dice su control para ese color (BI1: avisar o proponer una tarea).
#
# Para no hacer ruido: nada mientras está «aprendiendo», una sola vez por cambio de color y luego cada
# `cooldown_days` (3) si sigue igual.
class Bi::Controls::Check
  ACTIONS = %w[none notify task].freeze
  COOLDOWN_DAYS = 3

  def initialize(indicator)
    @indicator = indicator
    @board = indicator.bi_dashboard
    @account = indicator.account
  end

  def call
    result = Bi::Query.new(ctx, @indicator.spec, fresh: true).run(series: true, rows: true)
    evaluation = Bi::Controls::Evaluate.new(@indicator, result, metric: @indicator.metric).call
    fired = fire?(evaluation[:color])
    diagnosis = fired ? Bi::Controls::Diagnosis.new(ctx, @indicator, result, evaluation).text : nil
    save(result, evaluation, fired, diagnosis)
    act(evaluation, diagnosis, result) if fired
    evaluation
  rescue Bi::Query::Denied, Bi::Query::Unknown => e
    @indicator.update_columns(last_color: 'gray', last_checked_at: Time.current, last_result: { 'error' => e.message }) # rubocop:disable Rails/SkipsModelValidations
    nil
  end

  # El dueño del tablero (o el primer Administrador): sus permisos deciden qué ve la vigilancia. La zona es la del
  # navegador con que se guardó el tablero (filters['tz']).
  def ctx
    @ctx ||= Bi::Context.for(@account, owner, zone: ActiveSupport::TimeZone[@board.filters.to_h['tz'].to_s] || Time.zone)
  end

  def owner
    @owner ||= @board.user || @account.administrators.first
  end

  def recipients
    ids = Array(@indicator.control.to_h['notify_user_ids']).map(&:to_i)
    users = @account.users.where(id: ids).to_a
    users.presence || [owner].compact
  end

  private

  def control = @indicator.control.to_h

  def action_for(color) = ACTIONS.include?(control.dig('actions', color)) ? control.dig('actions', color) : default_action(color)

  # Por omisión: amarillo avisa, rojo propone una tarea («proponer» es el nivel por omisión del plan).
  def default_action(color) = color == 'red' ? 'task' : 'notify'

  def fire?(color)
    return false unless %w[yellow red].include?(color)
    return false if @indicator.learning? || action_for(color) == 'none'
    return true if @indicator.last_color != color || @indicator.last_alert_at.nil?

    @indicator.last_alert_at < (control['cooldown_days'].presence || COOLDOWN_DAYS).to_i.days.ago
  end

  def save(result, evaluation, fired, diagnosis)
    @indicator.bi_indicator_checks.create!(account: @account, color: evaluation[:color], fired: fired, diagnosis: diagnosis,
                                           value: { value: result['value'], currency: result['currency'], pct: evaluation[:pct],
                                                    goal: evaluation[:goal], reason: evaluation[:reason] }.compact)
    attrs = { last_color: evaluation[:color], last_checked_at: Time.current,
              last_result: result.slice('value', 'currency', 'compare', 'goal').merge('evaluation' => evaluation.stringify_keys) }
    attrs[:last_alert_at] = Time.current if fired
    attrs[:state] = 'active' if @indicator.state == 'learning' && !@indicator.learning?
    @indicator.update_columns(attrs) # rubocop:disable Rails/SkipsModelValidations
  end

  def act(evaluation, diagnosis, result)
    color = evaluation[:color]
    if action_for(color) == 'task'
      intervention = propose_task(color, diagnosis, result)
      Bi::Controls::Notifier.call(@indicator, recipients, color: color, text: diagnosis, intervention: intervention)
    else
      @indicator.bi_interventions.create!(account: @account, action: 'notify', status: 'done', color: color, diagnosis: diagnosis)
      Bi::Controls::Notifier.call(@indicator, recipients, color: color, text: diagnosis)
    end
  end

  # La tarea queda PROPUESTA: alguien la aprueba con un toque (tablero, celular o Dali) y entonces se crea.
  def propose_task(color, diagnosis, result)
    who = Array(result['rows']).first(Bi::Datasets::Base::LIST_LIMIT)
    @indicator.bi_interventions.create!(
      account: @account, action: 'task', status: 'proposed', color: color, diagnosis: diagnosis,
      payload: { 'title' => I18n.t('bi.task.title', name: @indicator.title).first(255),
                 'description' => Bi::Controls::TaskText.call(@indicator, diagnosis, who),
                 'assignee_id' => control['task_assignee_id'].presence || owner&.id,
                 'due_days' => 2 }
    )
  end
end
