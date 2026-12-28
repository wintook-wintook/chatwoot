# Soporte eficiente · F8, Contratos: «no me avisó que vencía», «no se renovó», «no se mandó la cotización de renovación». Lee lo que
# decide Contracts::Renewals (lo que ya avisó queda en contracts.renewal), sin avisar ni renovar:
#   …call(contract: 'Póliza anual') · …call(customer: 'Acme') · …call → cómo van los que ve
class Support::Checks::Rules::Contracts < Support::Checks::Rules::Base
  MODULE_KEY = 'contracts'.freeze
  WHERE = 'Contratos › «%<title>s»'.freeze
  TYPES = 'Ajustes › Tipos de contrato'.freeze

  def call(contract: nil, customer: nil)
    raise ArgumentError, 'Tu rol no entra a Contratos: pídeselo al Administrador.' unless @grant.allowed?(:clients) || @grant.allowed?(:sales)

    @contract = find_contract(contract, customer)
    return report('Tus contratos', overview) unless @contract

    report("El contrato «#{@contract.title}»", [state_finding, charge_finding, renewal_findings])
  end

  private

  def where = format(WHERE, title: @contract.title)

  # Igual que ContractsController#scope.
  def scope
    return @account.contracts if @grant.admin?

    organizations = Organizations::Visible.scope(@account, @grant, @user)
    @account.contracts.where(contact_id: @grant.contacts(@account.contacts).select(:id))
            .or(@account.contracts.where(contact_id: nil, organization_id: organizations.select(:id)))
  end

  def find_contract(title, customer)
    return if title.blank? && customer.blank?

    list = scope
    list = list.where('contracts.title ILIKE ?', like(title)) if title.present?
    list = of_client(list, customer) if customer.present?
    list.order(:status, updated_at: :desc).first ||
      raise(ArgumentError, "No encontré el contrato «#{title.presence || customer}» entre los que ves.")
  end

  def overview
    return [finding('none', 'ok', 'No tienes contratos a la vista')] if scope.none?

    counts = %w[renewal_due overdue ended].index_with { |state| scope.in_state(state, today).count }
    [renewals_off, finding('overview', 'ok', "#{scope.count} contratos: #{counts['renewal_due']} por renovar, #{counts['overdue']} con pago " \
                                             "vencido y #{counts['ended']} terminados",
                           action: 'Dime el contrato o el cliente y lo reviso a fondo.')]
  end

  def state_finding
    case @contract.state(today)
    when 'cancelled' then stopped("Está cancelado#{" desde el #{day(@contract.cancelled_on)}" if @contract.cancelled_on}")
    when 'suspended' then stopped('Está suspendido')
    when 'ended'
      finding('ended', 'fail', "Terminó el #{day(@contract.ends_on)} y no se renueva solo",
              action: 'Si el cliente sigue, ábrelo y dale «Renovar».', where: where)
    end
  end

  def stopped(title) = finding('stopped', 'fail', "#{title}: así no avisa ni se renueva", action: 'Reactívalo si sigue vigente.', where: where)

  def charge_finding
    return unless @contract.state(today) == 'overdue'

    finding('overdue', 'warn', "El cobro del #{day(@contract.next_charge_on)} está vencido",
            detail: 'La fecha de cobro avanza al registrar el pago; no avanza sola.', action: 'Si ya pagó, regístralo en el contrato.', where: where)
  end

  # ---- los avisos de renovación ----
  def renewal_findings
    return [] unless @contract.active?
    return [renewals_off] if renewals_off
    return [no_term] unless @contract.term_months && @contract.ends_on

    days_findings
  end

  def days_findings
    left = (@contract.ends_on - today).to_i
    return [(term_over if @contract.auto_renew)] if left.negative?

    first = @contract.contract_type.renewal_days.max
    left > first ? [not_yet(left, first)] : notice_findings(left)
  end

  def notice_findings(left)
    data = @contract.renewal.to_h
    noticed?(data) ? noticed(data) : [pending_notice(left)]
  end

  # Lo avisado es de este plazo; con otro fin de plazo se empieza de cero.
  def noticed?(data) = data['ends_on'] == @contract.ends_on.iso8601 && data['notified'].present?

  # «Se renueva solo» pasa al registrar el pago (Contract#register_payment!), no al llegar la fecha.
  def term_over
    finding('term_over', 'fail', "Su plazo terminó el #{day(@contract.ends_on)} y no se ha renovado",
            detail: 'Aunque dice que se renueva solo, eso pasa al registrar el pago del periodo que sigue.',
            action: 'Registra el pago, o ábrelo y dale «Renovar».', where: where)
  end

  def renewals_off
    return if @account.capability?(:renewals)

    finding('renewals_off', 'fail', 'Los avisos de renovación están apagados para tu empresa', action: 'Que un Administrador prenda «Renovaciones».',
                                                                                               where: 'Ajustes › Tu empresa › Módulos')
  end

  def no_term
    finding('no_term', 'fail', 'No tiene plazo, por eso nunca avisa que vence', action: 'Ponle el plazo en meses.', where: where)
  end

  def not_yet(left, first)
    finding('not_yet', 'ok', "Todavía no toca avisar: vence el #{day(@contract.ends_on)}, en #{left} días",
            detail: "Para este tipo de contrato, el primer aviso sale #{first} días antes.", where: TYPES)
  end

  def pending_notice(left)
    finding('pending_notice', 'warn', "Le quedan #{left} días y todavía no ha avisado",
            detail: 'Los avisos salen una vez al día, en la mañana. Si lo diste de alta o lo cambiaste hoy, sale mañana.',
            action: 'Si lleva así más de un día, levanta un caso a soporte.')
  end

  def noticed(data)
    owner = ::Contracts::Renewals.responsible(@contract)
    who = owner ? "a #{owner.name}" : 'a nadie: no tiene responsable'
    type = @contract.contract_type
    task = type.renewal?(:renewal_task)
    title = task ? "Ya avisó: dejó una tarea #{who}" : 'El aviso ya pasó, pero su tipo no deja tarea al responsable'
    [finding('noticed', task ? 'ok' : 'warn', title,
             detail: "Avisos hechos: #{data['notified'].sort.reverse.join(', ')} días antes.",
             action: (task ? 'Si debía avisarle a otra persona, cambia el responsable del contrato.' : 'Prende la tarea en su tipo de contrato.'),
             where: task ? where : TYPES), quote_finding(data, type)]
  end

  # La cotización de renovación que arma y manda el primer aviso.
  def quote_finding(data, type)
    return finding('quote_off', 'warn', 'Su tipo no arma la cotización de renovación', where: TYPES) unless type.renewal?(:renewal_opportunity)
    return quote_error(data['error']) if data['error'].present?
    return finding('quote_sent', 'ok', "La cotización de renovación se mandó el #{at(Time.zone.parse(data['sent_at']))}") if data['sent']

    unless type.renewal?(:renewal_notify)
      return finding('quote_notify_off', 'warn', 'La cotización de renovación se armó, pero su tipo no se la manda al cliente',
                     action: 'Mándasela tú desde Cotizaciones, o prende el envío en su tipo.', where: TYPES)
    end

    finding('quote_not_sent', 'fail', 'La cotización de renovación se armó, pero no se pudo mandar', detail: data['send_error'],
                                                                                                     action: 'Mándasela tú desde Cotizaciones.',
                                                                                                     where: 'Ventas › Cotizaciones')
  end

  def quote_error(error)
    no_contact = @contract.notify_contact.nil?
    finding('quote_failed', 'fail', "No se pudo armar la cotización de renovación#{': la organización no tiene un contacto principal' if no_contact}",
            detail: error,
            action: no_contact ? 'Ponle contacto al contrato o un contacto principal a la organización.' : 'Hazla tú desde Cotizaciones.',
            where: where)
  end
end
