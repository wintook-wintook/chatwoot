# frozen_string_literal: true

# Tablero de control — aprobar o descartar lo que propuso un indicador. Al aprobar una tarea se crea en la Agenda (tarea
# suelta) con el diagnóstico y la lista del «quién», asignada a quien diga la propuesta. Lo aprueba el Administrador o el
# dueño del tablero (desde el tablero, el celular o Dali).
module Bi::Interventions
  class Refused < StandardError; end

  module_function

  def can_decide?(intervention, account_user)
    return false unless account_user

    account_user.administrator? || intervention.bi_indicator.bi_dashboard.user_id == account_user.user_id
  end

  def approve!(intervention, user)
    raise Refused, I18n.t('bi.errors.decided') unless intervention.status == 'proposed'

    task = create_task(intervention, user)
    intervention.update!(status: 'done', decided_by: user, decided_at: Time.current,
                         result: intervention.result.to_h.merge('task_id' => task.id))
    task
  end

  def create_task(intervention, user)
    payload = intervention.payload.to_h
    CaseTask.create!(account: intervention.account, requester: user, title: payload['title'].to_s.first(255),
                     description: payload['description'].presence, due_at: (Time.current + payload['due_days'].to_i.days).end_of_day,
                     assignee: intervention.account.users.find_by(id: payload['assignee_id']) || user)
  end

  def reject!(intervention, user)
    raise Refused, I18n.t('bi.errors.decided') unless intervention.status == 'proposed'

    intervention.update!(status: 'rejected', decided_by: user, decided_at: Time.current)
  end

  def as_json(intervention)
    { id: intervention.id, action: intervention.action, status: intervention.status, color: intervention.color,
      diagnosis: intervention.diagnosis, title: intervention.payload['title'], indicator_id: intervention.bi_indicator_id,
      indicator: intervention.bi_indicator.title, dashboard_id: intervention.bi_indicator.bi_dashboard_id,
      decided_by: intervention.decided_by&.name, decided_at: intervention.decided_at, created_at: intervention.created_at,
      task_id: intervention.result['task_id'] }
  end
end
