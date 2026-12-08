# frozen_string_literal: true

# Asistente (Dali) — lo que pregunta quien dirige (2026-11-30). Reutiliza lo que ya calculan las pantallas, sin IA
# extra (Dali lo cuenta):
#   business_summary   ¿cómo va el negocio?, ¿qué necesita mi atención?, ¿cómo estamos atendiendo? (Mi negocio:
#                      V2::Reports::Cases::BusinessSummaryBuilder). Los que ven Mi negocio.
#   team_status        por persona: tareas vencidas y de hoy, casos abiertos y lo que reportó hoy. Quien ve la Agenda
#                      de todos (igual que «Día de:»).
#   collections_status cuánto nos deben, de cuándo, quién está vencido y las promesas de pago (Ventas › Cobranza,
#                      Receivables::Overview). Solo administradores, como la pantalla.
#   contracts_due      contratos que vencen y pólizas que se están quedando sin horas, casos o visitas (Clientes ›
#                      Contratos). Quien ve Clientes o Ventas; montos solo con «ver montos».
# Se incluye en Assistant::Tools.
module Assistant::ManagerTools
  # Con el análisis de conversaciones (Assistant::AnalysisTools), que también es de quien dirige.
  MANAGER_READ_TOOLS = (%w[business_summary team_status collections_status contracts_due] +
                        Assistant::AnalysisTools::ANALYSIS_READ_TOOLS + Assistant::SurveyTools::SURVEY_READ_TOOLS).freeze
  MANAGER_TOP = 8

  def tool_business_summary(args)
    return manager_refusal('Mi negocio es para administradores, supervisores y a quienes ellos autoricen.') unless summary_visible?

    current, previous = summary_ranges(args['period'].to_s)
    params = ActiveSupport::HashWithIndifferentAccess.new(since: current.first.to_i, until: current.last.to_i,
                                                          prev_since: previous.first.to_i, prev_until: previous.last.to_i)
    data = V2::Reports::Cases::BusinessSummaryBuilder.new(account: @account, params: params).build
    data.merge(period: "#{current.first.to_date} a #{current.last.to_date}", compared_with: "#{previous.first.to_date} a #{previous.last.to_date}",
               page: 'Inicio › Mi negocio',
               note: 'attention va de lo más grave a lo menos. Cuéntalo en bloques cortos: lo urgente primero y luego cada área.')
  end

  def tool_team_status(args)
    return manager_refusal('Ver al equipo es para quien ve la Agenda de todos.') unless team_visible?

    users = args['user_id'].present? ? @account.users.where(id: args['user_id']) : @account.users
    rows = users.to_a.map { |u| team_row(u) }.sort_by { |r| [-r[:overdue_tasks], r[:name].to_s] }
    { people: rows.first(MANAGER_TOP * 2), today: @zone.today.iso8601,
      note: 'reported_minutes_today = tiempo reportado hoy; 0 reportes puede ser que no ha registrado actividad.' }
  end

  def tool_collections_status(_args)
    return manager_refusal('La cobranza (saldos de clientes) solo la ven los administradores.') unless @grant.admin?

    today = @zone.today
    Receivables::Overview.call(@account, today: today).slice(:totals, :aging, :on_hold, :collected_30, :claims_pending, :last_import)
                         .merge(most_overdue: most_overdue_customers(today), promises_due: promises_due(today),
                                page: 'Ventas › Cobranza')
  end

  # Como la pantalla: con Clientes «solo lo suyo», solo los contratos de sus contactos (2026-12-04) y los de la empresa
  # sin contacto de sus organizaciones (2026-12-07).
  def visible_contracts
    scope = @account.contracts.active
    scope.where(contact_id: contacts.select(:id)).or(scope.where(contact_id: nil, organization_id: contacts.select(:organization_id)))
  end

  def tool_contracts_due(args)
    return manager_refusal('No tienes acceso a Contratos.') unless Assistant::Capabilities.contracts_view?(@grant)

    days = args['days'].to_i.positive? ? [args['days'].to_i, 120].min : 30
    today = @zone.today
    active = visible_contracts.includes(:contact, :organization, :contract_type)
    ending = active.where(ends_on: today..(today + days)).order(:ends_on).limit(MANAGER_TOP * 3).map { |c| contract_row(c) }
    { ending_within_days: days, ending: ending, policies_running_out: policies_running_out(active),
      page: 'Clientes › Contratos' }
  end

  private

  def manager_refusal(hint) = { available: false, hint: hint }

  def summary_visible? = CaseSetting.for_account(@account).business_summary_visible_to?(@user)

  def team_visible? = Assistant::Capabilities.team_view?(@grant)

  # week = últimos 7 días; month = este mes; last_month = el mes pasado. Cada uno contra el período anterior igual.
  def summary_ranges(period)
    now = @zone.now
    case period
    when 'month'
      start = now.beginning_of_month
      [start..now, (start - 1.month)..(now - 1.month)]
    when 'last_month'
      start = (now - 1.month).beginning_of_month
      [start..start.end_of_month, (start - 1.month)..(start - 1.month).end_of_month]
    else
      [(now - 7.days)..now, (now - 14.days)..(now - 7.days)]
    end
  end

  def team_row(user)
    today = @zone.today
    tasks = @account.case_tasks.pending.where(assignee_id: user.id)
    reports = @account.task_reports.where(user_id: user.id, created_at: today.all_day)
    { user_id: user.id, name: user.name, overdue_tasks: tasks.where(due_at: ...today.beginning_of_day).count,
      due_today: tasks.where(due_at: today.all_day).count,
      open_cases: @account.case_tickets.where(assignee_id: user.id, status: CaseTicket::PENDING_STATUSES).count,
      reports_today: reports.count, reported_minutes_today: reports.sum(:minutes).to_i }
  end

  def most_overdue_customers(today)
    sums = @account.receivables.collectable.where(due_on: ...today).group(:receivable_customer_id, :currency).sum(:balance)
    names = @account.receivable_customers.where(id: sums.keys.map(&:first)).pluck(:id, :name).to_h
    sums.sort_by { |_k, v| -v }.first(MANAGER_TOP).map do |(id, currency), balance|
      { customer: names[id], overdue_balance: balance.to_f, currency: currency }
    end
  end

  def promises_due(today)
    @account.payment_promises.pending.where(promised_on: ..today).includes(:receivable_customer).order(:promised_on)
            .limit(MANAGER_TOP).map do |p|
      { customer: p.receivable_customer&.name, amount: p.amount&.to_f, promised_on: p.promised_on.iso8601,
        overdue: p.promised_on < today }
    end
  end

  def contract_row(contract)
    row = { title: contract.title, client: contract.organization&.name || contract.contact&.name, ends_on: contract.ends_on&.iso8601,
            type: contract.contract_type&.name, auto_renew: contract.auto_renew,
            renewal_quote_sent: contract.renewal.to_h['sent_at'].present? }
    @grant.can?(:see_amounts) ? row.merge(price: contract.price.to_f, currency: contract.currency) : row
  end

  # Pólizas con lo incluido usado al 80 % o más en su periodo.
  def policies_running_out(active)
    rows = active.limit(200).filter_map { |contract| policy_row(contract) }
    rows.sort_by { |r| -r[:percent].to_i }.first(MANAGER_TOP)
  end

  def policy_row(contract)
    usage = Contracts::Included.new(contract, @zone.today)
    u = usage.active? ? usage.usage : nil
    return unless u && u[:percent].to_i >= 80

    { title: contract.title, client: contract.organization&.name || contract.contact&.name, kind: u[:kind],
      used: u[:used], included: u[:amount], left: u[:left], percent: u[:percent] }
  end
end
