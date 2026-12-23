# Soporte eficiente · F5 (docs/soporte_eficiente_plan.md), reglas de Cobranza: «no le cobró», «el saldo está mal», «no salen
# los recordatorios». Las mismas reglas de Receivables::Outreach, sin mandar nada:
#   Support::Checks::Rules::Collections.new(account:, user:, grant:, zone:).call               → el agente, la cartera y a cuántos les toca
#   …call(customer: 'Grúas del Norte')                                                       → ese cliente (nombre, RFC o clave)
# Solo Administradores, como la pantalla (son saldos de clientes).
class Support::Checks::Rules::Collections
  include Support::Checks::Rules::CollectionsAgent
  include Support::Checks::Rules::CollectionsCustomer

  UPLOAD = 'Cobranza › Subir la cartera'.freeze
  OLD_IMPORT = 8.days
  SCANNED = 200
  # Motivo de Receivables::Outreach → [código, ¿es lo esperado?, qué hacer]
  REASONS = {
    'sin WhatsApp ni correo' => ['unreachable', false, 'Corrige su teléfono o su correo en su ficha de contacto.'],
    'se dio de baja' => ['opted_out', false, 'Pidió que no le escriban: cóbrale por otro medio.'],
    'debe menos del mínimo' => ['below_minimum', true, 'Si quieres cobrarle, baja el saldo mínimo del agente.'],
    'promesa vigente' => ['promise', true, nil],
    'ya lo están atendiendo' => ['busy', true, nil],
    'todavía no le toca' => ['not_due', true, nil],
    'sin plantilla para su etapa' => ['no_template', false, 'Elige una plantilla aprobada para esa etapa en el agente de Cobranza.']
  }.freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(customer: nil)
    raise ArgumentError, 'Cobranza solo la revisa un Administrador de la cuenta.' unless @grant.admin?

    if customer.present?
      @customer = find_customer(customer)
      return report("«#{@customer.name}» en Cobranza", customer_findings)
    end

    report('Cobranza', [import_finding, *agent_findings, pending_finding, *reach_findings])
  end

  private

  def report(target, findings) = Support::Report.new(check: 'module_rules', target: target, findings: findings.compact)
  def finding(key, status, title, **) = Support::Finding.new(code: "rules.collections.#{key}", status: status, title: title, **)
  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')
  def money(amount) = Receivables::Summary.money(amount)

  # ---- la cartera ----
  def last_import = @last_import ||= @account.receivable_imports.order(created_at: :desc).first

  def import_finding
    unless last_import
      return if @account.receivables.exists?

      return finding('no_portfolio', 'fail', 'No has subido tu cartera', action: 'Súbela: una fila por cada factura con saldo.', where: UPLOAD)
    end
    old = last_import.created_at < OLD_IMPORT.ago
    finding('import', old ? 'warn' : 'ok', "Tu último corte es del #{at(last_import.created_at)}",
            detail: 'Los saldos son los de ese corte: lo que te pagaron después no se ve hasta el siguiente.',
            action: ('Sube un corte nuevo para no cobrar lo que ya pagaron.' if old), where: (UPLOAD if old))
  end

  def pending_finding
    owing = @account.receivables.open_balance.select(:receivable_customer_id)
    count = @account.receivable_customers.pending.where(id: owing).count
    return if count.zero?

    finding('pending_link', 'warn', "#{count} #{count == 1 ? 'cliente con saldo está' : 'clientes con saldo están'} «Por ligar»: no se les cobra",
            detail: 'No los encontramos por su WhatsApp, correo o RFC.', action: 'Lígalos a su contacto, o dales «Crear».', where: CUSTOMERS)
  end

  # Cuántos entrarían hoy y por qué no los demás.
  def reach_findings
    list = @account.receivable_customers.linked.where.not(contact_id: nil).includes(:contact)
                   .where(id: @account.receivables.collectable.select(:receivable_customer_id))
                   .order(Arel.sql('last_contacted_at ASC NULLS FIRST')).limit(SCANNED).to_a
    return [] if list.empty?

    working.flat_map { |agent| reach_of(agent, list) }
  end

  def reach_of(agent, list)
    outreach = Receivables::Outreach.new(agent)
    counts = list.map { |customer| outreach.reason_for(customer) }.tally
    ready = counts.delete(nil).to_i
    total = "#{list.size} clientes con saldo#{' revisados' if list.size == SCANNED}"
    [finding('reach', 'ok', "De #{total}, hoy le toca recordatorio a #{ready}")] +
      counts.map { |reason, count| reason_finding(reason, "#{reason.upcase_first}: #{count}") }
  end

  def reason_finding(reason, title, detail: nil)
    code, expected, action = REASONS.fetch(reason, ['other', false, nil])
    finding("skipped_#{code}", expected ? 'ok' : 'warn', title, detail: detail, action: action)
  end
end
