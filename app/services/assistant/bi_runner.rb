# frozen_string_literal: true

# Asistente (Dali) — hace lo que el usuario confirmó del Tablero de control: aprobar (crea la tarea) o descartar lo que
# propuso un indicador. Se incluye en Assistant::Executor.
module Assistant::BiRunner
  def run_bi_decision(payload)
    intervention = @account.bi_interventions.find(payload['intervention_id'])
    account_user = @account.account_users.find_by(user_id: @user.id)
    raise Assistant::Executor::Refused, 'Solo el Administrador o el dueño del tablero decide.' unless Bi::Interventions.can_decide?(intervention,
                                                                                                                                    account_user)

    if payload['decision'] == 'reject'
      Bi::Interventions.reject!(intervention, @user)
      return done("Descartado: #{intervention.payload['title']}", "#{base}/control-boards")
    end

    Bi::Interventions.approve!(intervention, @user)
    done("Tarea «#{intervention.payload['title']}»", "#{base}/tickets/tasks")
  rescue Bi::Interventions::Refused => e
    raise Assistant::Executor::Refused, e.message
  end
end
