# frozen_string_literal: true

# Asistente (Dali) — agente de soporte · F19 (docs/agente_soporte_plan.md §10.2): hace el arreglo que el usuario
# confirmó en su tarjeta. Solo cuenta la ficha (Support::FixTicket): lo que se aplica es lo que el servidor guardó al
# revisar, no lo que mande el navegador. Se vuelve a validar el permiso y que el problema siga; se aplica en una
# transacción, queda en la bitácora (SupportFixLog) y se vuelve a revisar. Se incluye en Assistant::Executor.
module Assistant::SupportFixRunner
  def run_support_fix(payload)
    data = Support::FixTicket.take!(payload['ticket'], account: @account, user: @user)
    raise Assistant::Executor::Refused, 'Ese arreglo ya venció o ya se usó: vuelve a pedirme la revisión.' unless data

    fix = Support::Fixes.build(data['key'], account: @account, user: @user, grant: @grant, params: data['params'])
    raise Assistant::Executor::Refused, 'No tienes permiso para hacer este arreglo.' unless fix&.allowed?
    raise Assistant::Executor::Refused, fix.blocker if fix.blocker
    return { 'label' => 'Ya estaba arreglado: no cambié nada.' } unless fix.needed?

    log = ActiveRecord::Base.transaction { support_fix_log!(fix, data, fix.apply!) }
    { 'label' => fix.needed? ? 'Lo cambié, pero la revisión sigue viendo el problema: levanta un caso.' : fix.done,
      'fix_log_id' => log.id }
  end

  private

  def support_fix_log!(fix, data, change)
    SupportFixLog.create!(account: @account, user: @user, support_session_id: data['session_id'], fix_key: data['key'],
                          finding_code: data['finding_code'], params: fix.params, before: change[:before], after: change[:after],
                          source: 'panel')
  end
end
