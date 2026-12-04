# frozen_string_literal: true

# Asistente (Dali) — obligations_due(days, mine): lo pendiente del calendario de obligaciones que vence pronto o ya
# venció (Obligations::Calendar#upcoming). Solo con la capacidad :obligations y si quien pregunta ve Servicio; con
# «solo lo suyo», solo lo que tiene a su cargo. Se incluye en Assistant::Tools.
module Assistant::ObligationTools
  OBLIGATION_READ_TOOLS = %w[obligations_due].freeze

  def tool_obligations_due(args)
    refusal = obligations_refusal
    return refusal if refusal

    mine = args['mine'] == true || (@grant.own?('service') && !@grant.admin?)
    days = args['days'].to_i.positive? ? [args['days'].to_i, 60].min : 7
    rows = Obligations::Calendar.new(@account, today: Time.current.in_time_zone(@zone).to_date)
                                .upcoming(days: days, user_id: mine ? @user.id : nil)
    { obligations: rows, total: rows.size, page: 'Clientes › Obligaciones' }
  end

  private

  def obligations_refusal
    unless @account.capability?(:obligations)
      return { available: false, hint: 'Esta cuenta no tiene prendido el calendario de obligaciones (Ajustes › Tu empresa).' }
    end

    { available: false, hint: 'No tienes acceso a Servicio.' } unless @grant.admin? || @grant.allowed?('service')
  end
end
