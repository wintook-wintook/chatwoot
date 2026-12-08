# frozen_string_literal: true

# Plan-Organizador-Sectores F1.2 «Lo incluido en la póliza» (C-BOLSA, capacidad :included; Plan-Contratos R3).
# Un contrato trae horas, casos o visitas por mes o por año (el suyo o el de su tipo, Contract#included_plan), y lo
# que se le trabaja al cliente se descuenta solo:
#   hours   minutos de case_time_entries de sus casos (los marcados «cobrable» o «interno» no cuentan)
#   cases   casos de servicio (soporte u orden de trabajo) que abrió en el periodo
#   visits  visitas hechas (case_meetings «held») de sus órdenes de trabajo
# «Sus casos»: los del contacto del contrato o de su organización. El periodo anual corre desde el aniversario.
#
#   Contracts::Included.new(contract).usage → { kind:, amount:, used:, left:, percent:, from:, to: }
#   #alert!  aviso al 80 % y al 100 % (tarea al responsable, una vez por periodo; contracts.included['alerts'])
class Contracts::Included
  KINDS = %w[hours cases visits].freeze
  PERIODS = %w[month year].freeze
  THRESHOLDS = [80, 100].freeze
  UNITS = { 'hours' => 'h', 'cases' => 'casos', 'visits' => 'visitas' }.freeze

  # { kind, amount, period } válido o nil.
  def self.normalize(raw)
    raw = raw.to_h.stringify_keys
    amount = raw['amount'].to_d
    return unless KINDS.include?(raw['kind']) && amount.positive?

    { 'kind' => raw['kind'], 'amount' => amount.round(2).to_f, 'period' => PERIODS.include?(raw['period']) ? raw['period'] : 'month' }
  end

  # Lo que trae el contrato, escrito para personas: «10 h al mes».
  def self.describe(plan)
    return '' unless plan

    per = plan['period'] == 'year' ? 'al año' : 'al mes'
    "#{format_amount(plan['amount'])} #{UNITS[plan['kind']]} #{per}"
  end

  def self.format_amount(value) = (value.to_f % 1).abs < 0.05 ? value.to_f.round.to_s : value.to_f.round(1).to_s

  # Los saldos de las pólizas del cliente de un caso (el aviso del detalle del caso), con la capacidad prendida.
  def self.for_customer(account, contact_id, organization_id)
    return [] unless account.capability?(:included) && (contact_id || organization_id)

    scope = of_customer(account.contracts.active.includes(:contract_type, :account), contact_id, organization_id)
    scope.limit(10).filter_map do |contract|
      usage = new(contract).usage
      usage && { contract_id: contract.id, title: contract.title, **usage }
    end
  end

  # Lo del contacto o de su organización. Sin contacto, solo lo de la organización (si no, entrarían los registros sin
  # contacto de toda la cuenta); sin ninguno de los dos, nada.
  def self.of_customer(scope, contact_id, organization_id)
    return scope.none if contact_id.blank? && organization_id.blank?
    return scope.where(contact_id: contact_id) unless organization_id
    return scope.where(organization_id: organization_id) if contact_id.blank?

    scope.where(contact_id: contact_id).or(scope.where(organization_id: organization_id))
  end

  def initialize(contract, today = Date.current)
    @contract = contract
    @today = today
    @plan = contract.included_plan
  end

  attr_reader :contract, :plan

  def active? = plan.present? && contract.active?

  def usage
    return unless plan

    amount = plan['amount'].to_f
    used = used_amount.round(1)
    { kind: plan['kind'], period: plan['period'], amount: amount, used: used, left: [amount - used, 0].max.round(1),
      over: [used - amount, 0].max.round(1), percent: amount.positive? ? (used * 100 / amount).round : 0,
      from: range.first, to: range.last, text: text(amount, used) }
  end

  def alert!
    return unless active?

    data = usage
    hit = THRESHOLDS.select { |t| data[:percent] >= t } - alerted
    return if hit.empty?

    create_task(data, hit.max)
    remember!(hit)
    hit.max
  end

  def range
    @range ||= plan && plan['period'] == 'year' ? year_range : @today.all_month
  end

  def tickets
    self.class.of_customer(contract.account.case_tickets, contract.contact_id, contract.organization_id)
  end

  private

  def period_key = range.first.iso8601

  def alerted = Array(contract.included.to_h.dig('alerts', period_key))

  # Solo se guarda lo avisado del periodo actual.
  def remember!(hit)
    alerts = { period_key => (alerted + hit).sort }
    contract.update_columns(included: contract.included.to_h.merge('alerts' => alerts)) # rubocop:disable Rails/SkipsModelValidations
  end

  def year_range
    start = contract.starts_on || @today.beginning_of_year
    start = start.advance(years: 1) while start.advance(years: 1) <= @today
    start = start.advance(years: -1) while start > @today
    start..(start.advance(years: 1) - 1)
  end

  def window = range.first.beginning_of_day..range.last.end_of_day

  def used_amount
    case plan['kind']
    when 'hours' then hours
    when 'cases' then service_tickets.where(created_at: window).count
    else CaseMeeting.where(case_ticket_id: service_tickets.select(:id), status: :held, starts_at: window).count
    end
  end

  def hours
    CaseTimeEntry.where(case_ticket_id: tickets.select(:id), started_at: window)
                 .where('case_time_entries.billing IS NULL OR case_time_entries.billing = ?', 'included')
                 .sum(:minutes).to_f / 60
  end

  def service_tickets
    tickets.joins(:case_type).where(case_types: { case_class: [CaseType.case_classes[:support], CaseType.case_classes[:work_order]] })
  end

  def text(amount, used)
    unit = UNITS[plan['kind']]
    left = amount - used
    if left.negative?
      "Ya usó todo lo de su póliza (#{self.class.format_amount(amount)} #{unit}) y lleva #{self.class.format_amount(-left)} #{unit} de más"
    else
      "Le quedan #{self.class.format_amount(left)} de #{self.class.format_amount(amount)} #{unit} de su póliza"
    end
  end

  def create_task(data, threshold)
    CaseTask.create!(account: contract.account, assignee: Contracts::Renewals.responsible(contract), contact_id: contract.contact_id,
                     organization_id: contract.organization_id, title: task_title(data, threshold), due_at: 1.day.from_now,
                     description: "#{data[:text]} (#{data[:from].strftime('%d/%m/%Y')} al #{data[:to].strftime('%d/%m/%Y')}). " \
                                  'Lo que se pase de lo incluido se cobra aparte: ofrécele una cotización o más horas.')
  end

  def task_title(data, threshold)
    who = "#{contract.title} de #{contract.client_name}"
    (threshold >= 100 ? "Póliza agotada: #{who}" : "Póliza al #{data[:percent]} %: #{who}").first(255)
  end
end
