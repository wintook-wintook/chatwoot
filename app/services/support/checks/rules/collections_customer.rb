# Soporte eficiente · F5: un cliente de la cartera a fondo: qué debe y de dónde sale, qué facturas están detenidas, si está ligado,
# por qué hoy no le toca y si su último recordatorio salió. La usa Support::Checks::Rules::Collections.
module Support::Checks::Rules::CollectionsCustomer
  CUSTOMERS = 'Cobranza › Clientes'.freeze

  private

  def find_customer(value)
    text = value.to_s.squish
    scope = @account.receivable_customers
    scope.where('LOWER(name) = :v OR LOWER(rfc) = :v OR LOWER(external_key) = :v', v: text.downcase).first ||
      scope.where('name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(text)}%").order(:name).first ||
      raise(ArgumentError, "No encontré a «#{text}» en tu cartera: puede que no venga en el último corte.")
  end

  def customer_findings
    out = [balance_finding, *held_findings, (own_finding if owns_open?), link_finding]
    out += agent_findings.select { |item| item.status == 'fail' } + turn_findings if collectable_link?
    out + [delivery_finding, contacted_finding]
  end

  def collectable_link? = @customer.link_status == 'linked' && @customer.contact_id.present?
  def open_receivables = @open_receivables ||= @customer.receivables.open_balance.order(:due_on).to_a

  def balance_finding
    return finding('no_balance', 'ok', 'No tiene saldo pendiente en tu cartera', detail: source_text) if open_receivables.empty?

    lines = open_receivables.first(5).map { |item| "#{item.folio} #{money(item.balance)}, vence el #{item.due_on.strftime('%d/%m')}" }
    count = open_receivables.size
    finding('balance', 'ok', "Debe #{money(open_receivables.sum(&:balance))} en #{count} #{count == 1 ? 'factura' : 'facturas'}",
            detail: "#{lines.join(' · ')}. #{source_text}")
  end

  def source_text
    return 'No hay cortes de cartera.' unless last_import

    "Sale de tu corte del #{at(last_import.created_at)}: si pagó después, o ese saldo está mal en tu archivo, se corrige al subir el siguiente."
  end

  # «Ya pagué» y aclaraciones: el agente deja de cobrar esas facturas.
  def held_findings
    claimed, rest = open_receivables.partition(&:claimed_at)
    disputed = rest.select(&:disputed_at)
    [(claimed_finding(claimed) if claimed.any?), (disputed_finding(disputed) if disputed.any?)].compact
  end

  def claimed_finding(list)
    waiting = @customer.payment_claims.exists?(status: 'pending')
    detail = "Dijo que ya pagó (#{list.map(&:folio).join(', ')}): esas facturas no se cobran#{' hasta que revises su comprobante' if waiting}."
    finding('claimed', 'warn', 'Tiene un «ya pagué» pendiente',
            detail: detail, where: 'Cobranza › Comprobantes', action: waiting ? 'Valídalo o recházalo.' : 'Se cierra con el siguiente corte.')
  end

  def disputed_finding(list)
    finding('disputed', 'warn', "En aclaración: #{list.map(&:folio).join(', ')}",
            detail: 'Mientras esté en aclaración no se le cobra.', action: 'Resuélvela con el cliente.', where: CUSTOMERS)
  end

  def owns_open? = open_receivables.any? { |item| Receivables::Payments.own?(item) }

  def own_finding
    finding('own', 'warn', 'Tiene cuentas que nacieron en el sistema (hitos o pedidos a crédito)',
            detail: 'Esas no vienen en tu archivo: el corte no las cierra.', where: CUSTOMERS,
            action: 'Si ya pagó, dale «Registrar pago» en la factura.')
  end

  def link_finding
    return if collectable_link?
    if @customer.link_status == 'ignored'
      return finding('ignored', 'fail', 'Está en «Ignorados»: no se le cobra', action: 'Lígalo a su contacto.', where: CUSTOMERS)
    end

    finding('not_linked', 'fail', 'Está «Por ligar»: no se le cobra',
            detail: 'No sabemos a qué contacto escribirle.', action: 'Lígalo a su contacto, o dale «Crear».', where: CUSTOMERS)
  end

  def turn_findings
    return [] unless @customer.receivables.collectable.exists?

    working.map do |agent|
      reason = Receivables::Outreach.new(agent).reason_for(@customer)
      next finding('turn', 'ok', 'Hoy sí le toca recordatorio', detail: schedule_finding(agent).title) unless reason

      reason_finding(reason, "Hoy no se le cobra: #{reason}", detail: turn_detail(reason, agent))
    end
  end

  def turn_detail(reason, agent)
    case reason
    when 'promesa vigente'
      "Prometió pagar el #{@customer.payment_promises.pending.maximum(:promised_on).strftime('%d/%m')}; se le busca después de esa fecha."
    when 'todavía no le toca' then not_due_detail(function(agent))
    when 'debe menos del mínimo' then "El mínimo del agente es #{money(function(agent).setting(:min_balance))}."
    when 'sin plantilla para su etapa' then "Su etapa: #{STAGES[Receivables::Summary.new(@customer).stage]}."
    end
  end

  def not_due_detail(options)
    if Receivables::Summary.new(@customer).stage == 'preventive'
      return "Nada está vencido; el aviso previo sale #{options.setting(:remind_before_days)} días antes, una vez."
    end

    "Se le escribió el #{at(@customer.last_contacted_at)} y se le busca cada #{options.setting(:every_days)} días."
  end

  # El último recordatorio por WhatsApp que Meta no aceptó.
  def delivery_finding
    last = TrackingDelivery.joins(:contact_tracking)
                           .where(contact_trackings: { contact_id: @customer.contact_id, tracking_template_id: agents.map(&:id) })
                           .order(:id).last
    return unless @customer.contact_id && last&.status == 'failed'

    base = Support::ErrorCatalog.translate(provider: 'whatsapp', error: "#{last.error_code}: #{last.error_title}")
    finding('not_delivered', 'fail', "Su último recordatorio (#{at(last.created_at)}) no salió: #{base.title.downcase_first}",
            detail: base.detail, action: base.action, where: base.where)
  end

  def contacted_finding
    return unless @customer.last_contacted_at

    finding('contacted', 'ok', "Último recordatorio: #{at(@customer.last_contacted_at)} (#{@customer.touches} en total)")
  end
end
