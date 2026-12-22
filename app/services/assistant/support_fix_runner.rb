# frozen_string_literal: true

# Asistente (Dali) — agente de soporte · F19–F21 (docs/agente_soporte_plan.md §10.2): hace el arreglo que el usuario
# confirmó en su tarjeta. Solo cuenta la ficha (Support::FixTicket): lo que se aplica es lo que el servidor guardó al
# revisar, no lo que mande el navegador. Se vuelve a validar el permiso y que el problema siga; se aplica en una
# transacción, queda en la bitácora (SupportFixLog) y se vuelve a revisar. Se incluye en Assistant::Executor.
#   F21: si funcionó se aprende como solución de ese hallazgo (D16f) y los reversibles se deshacen 24 h (D16c).
module Assistant::SupportFixRunner
  UNDO_FOR = 24.hours

  def run_support_fix(payload)
    data = Support::FixTicket.take!(payload['ticket'], account: @account, user: @user)
    raise Assistant::Executor::Refused, 'Ese arreglo ya venció o ya se usó: vuelve a pedirme la revisión.' unless data

    fix = support_fix_ready!(data)
    support_fix_choose!(fix, payload['choice'])
    return { 'label' => 'Ya estaba arreglado: no cambié nada.' } unless fix.needed?

    log = ActiveRecord::Base.transaction { support_fix_log!(fix, data, fix.apply!) }
    support_fix_result(fix, log)
  end

  # F21 (D16c): solo quien lo hizo, dentro de 24 h, una vez, y si sigue teniendo el permiso.
  def run_support_fix_undo(payload)
    log = support_fix_undoable_log!(payload['fix_log_id'])
    fix = Support::Fixes.build(log.fix_key, account: @account, user: @user, grant: @grant, params: log.params)
    raise Assistant::Executor::Refused, 'Ese arreglo no se puede deshacer.' unless fix&.reversible?
    raise Assistant::Executor::Refused, 'No tienes permiso para deshacerlo.' unless fix.allowed?

    ActiveRecord::Base.transaction do
      fix.undo!(before: log.before, after: log.after)
      log.update!(undone_at: Time.current)
    end
    { 'label' => 'Deshecho: quedó como estaba.', 'fix_log_id' => log.id, 'undone' => true }
  rescue ArgumentError => e
    raise Assistant::Executor::Refused, e.message
  end

  private

  def support_fix_undoable_log!(id)
    log = SupportFixLog.find_by(id: id, account_id: @account.id, user_id: @user.id)
    raise Assistant::Executor::Refused, 'No encontré ese arreglo.' unless log
    raise Assistant::Executor::Refused, 'Ese arreglo ya se deshizo.' if log.undone_at
    raise Assistant::Executor::Refused, 'Ya pasaron más de 24 horas: cámbialo a mano en su pantalla.' if log.created_at < UNDO_FOR.ago

    log
  end

  def support_fix_ready!(data)
    fix = Support::Fixes.build(data['key'], account: @account, user: @user, grant: @grant, params: data['params'])
    raise Assistant::Executor::Refused, 'No tienes permiso para hacer este arreglo.' unless fix&.allowed?
    raise Assistant::Executor::Refused, fix.blocker if fix.blocker

    fix
  end

  # Lote 2 (F22): del navegador solo cuenta la opción, y solo si es una de las que arma el servidor.
  def support_fix_choose!(fix, value)
    fix.choose!(value) if fix.options
  rescue ArgumentError => e
    raise Assistant::Executor::Refused, e.message
  end

  def support_fix_result(fix, log)
    return { 'label' => 'Lo cambié, pero la revisión sigue viendo el problema: levanta un caso.', 'fix_log_id' => log.id } if fix.needed?

    support_fix_learn(log)
    { 'label' => fix.done, 'fix_log_id' => log.id, 'undo_until' => (log.created_at + UNDO_FOR if fix.reversible?)&.iso8601 }.compact
  end

  def support_fix_log!(fix, data, change)
    SupportFixLog.create!(account: @account, user: @user, support_session_id: data['session_id'], fix_key: data['key'],
                          finding_code: data['finding_code'], params: fix.params, before: change[:before], after: change[:after],
                          source: data['source'].presence || 'panel')
  end

  # D16f: si funcionó (la revisión ya no lo ve), el «qué hacer» de ese hallazgo queda como solución aprobada.
  def support_fix_learn(log)
    session = log.support_session
    Support::Solutions.learn_from_finding!(session, log.finding_code) if session && log.finding_code
  rescue ArgumentError, ActiveRecord::RecordInvalid => e
    Rails.logger.info("[Support::Fix] no se aprendió #{log.finding_code}: #{e.message}")
  end
end
