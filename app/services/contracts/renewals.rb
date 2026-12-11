# frozen_string_literal: true

# Plan-Organizador-Sectores F1.1 «Renovaciones» (C-VENCE, capacidad :renewals; Plan-Contratos R2). Cada día
# (Contracts::DailyJob), por cada contrato activo con fin de plazo, en los días de aviso de su tipo (60/30/7 por
# omisión, ContractType#renewal_days):
#   · al primer aviso: oportunidad de renovación con su cotización ya armada (el producto del catálogo del contrato
#     con su precio vigente y la cantidad; si no tiene producto, el concepto y el precio del contrato) y se la manda
#     al cliente por su conversación más reciente (Quotes::Delivery, igual que «Enviar» en Cotizaciones)
#   · en cada aviso: tarea al responsable (el del contrato, el del contacto o el primer administrador)
# Idempotente: contracts.renewal = { ends_on, notified: [60, 30], ticket_id, quote_id, sent_at, renewed_at };
# un plazo nuevo (otro ends_on) empieza de cero. Al ganar la cotización (Quotes::StatusService), el contrato se
# renueva solo (Contract#renew!).
class Contracts::Renewals
  def self.responsible(contract)
    contract.assignee || contract.contact&.owner || contract.organization&.owner ||
      contract.account.users.merge(AccountUser.administrator).order(:id).first ||
      contract.account.users.order(:id).first
  end

  # La cotización de renovación ganada renueva su contrato (un plazo más) y deja anotado cuándo.
  def self.quote_won(quote)
    contract = quote.account.contracts.find_by("contracts.renewal->>'quote_id' = ?", quote.id.to_s)
    return unless contract && contract.renewal.to_h['renewed_at'].blank?

    new_price!(contract, quote)
    contract.renew! || contract.save!
    contract.update_columns(renewal: contract.renewal.to_h.merge('renewed_at' => Time.current.iso8601)) # rubocop:disable Rails/SkipsModelValidations
    contract
  end

  # Su precio especial pasa al de la cotización aceptada (si tiene un solo concepto).
  def self.new_price!(contract, quote)
    return if contract.price_from_catalog || !quote.items.one?

    contract.price = quote.items.first.unit_price
  end

  def initialize(contract, today = Date.current)
    @contract = contract
    @today = today
    @type = contract.contract_type
  end

  # Los días de aviso que tocan hoy y no se han avisado (vacío si nada).
  def due_days
    return [] unless @contract.active? && @contract.ends_on && @contract.term_months

    left = (@contract.ends_on - @today).to_i
    return [] if left.negative?

    @type.renewal_days.select { |d| left <= d } - state['notified']
  end

  def call
    days = due_days
    return if days.empty?

    first = state['notified'].empty?
    data = state
    data.merge!(opportunity!) if first && @type.renewal?(:renewal_opportunity)
    data['task_id'] = task!(data).id if @type.renewal?(:renewal_task)
    data['notified'] = (data['notified'] + days).uniq.sort.reverse
    @contract.update_columns(renewal: data) # rubocop:disable Rails/SkipsModelValidations
    data
  end

  private

  def owner = @owner ||= self.class.responsible(@contract)

  def left_days = (@contract.ends_on - @today).to_i

  # Lo guardado del plazo actual (si el plazo cambió, se empieza de cero).
  def state
    @state ||= begin
      saved = @contract.renewal.to_h
      ends = @contract.ends_on.iso8601
      saved['ends_on'] == ends ? saved.merge('notified' => Array(saved['notified'])) : { 'ends_on' => ends, 'notified' => [] }
    end
  end

  def opportunity!
    quote = build_quote
    ticket = quote.opportunity
    ticket&.update_columns(title: "Renovación: #{@contract.title}".first(255)) # rubocop:disable Rails/SkipsModelValidations
    result = { 'quote_id' => quote.id, 'ticket_id' => ticket&.id }
    result.merge(deliver(quote))
  rescue Quotes::Builder::Error, ActiveRecord::RecordInvalid => e
    Rails.logger.warn("[Contracts::Renewals] #{@contract.id}: #{e.message}")
    { 'error' => e.message.first(200) }
  end

  def build_quote
    attrs = quote_attrs
    quote = begin
      Quotes::Builder.new(@contract.account, owner).create!(attrs, create_opportunity: true)
    rescue Quotes::Builder::Error
      Quotes::Builder.new(@contract.account, owner).create!(attrs, create_opportunity: false)
    end
    quote.items.create!(item_attrs)
    quote.recalculate!
    quote.update!(valid_until: [@contract.ends_on, quote.valid_until].compact.max)
    quote
  end

  # Un contrato de la empresa sin contacto: la cotización va a su contacto principal (2026-12-07).
  def quote_attrs
    { contact_id: @contract.notify_contact&.id, assignee_id: owner&.id, currency: @contract.currency,
      organization_id: @contract.organization_id,
      notes: "Renovación de «#{@contract.title}»: nuevo plazo a partir del #{@contract.ends_on.strftime('%d/%m/%Y')}." }
  end

  def item_attrs
    item = @contract.catalog_item
    base = { account_id: @contract.account_id, quantity: @contract.quantity, position: 0, discount_percent: 0 }
    return base.merge(description: @contract.title, unit_price: @contract.price, tax_percent: 0) unless item

    base.merge(catalog_item_id: item.id, description: item.name, kind: item.kind, unit: item.unit,
               unit_price: item.quote_unit_price(item.price), tax_percent: item.quote_tax_percent,
               tax_rate_id: item.effective_tax_rate&.id, withholdings: item.quote_withholdings,
               extra_taxes: item.quote_extra_taxes)
  end

  # Se la manda al cliente (si el tipo lo pide y tiene conversación); si no se puede, queda en la tarea.
  def deliver(quote)
    return { 'sent' => false } unless @type.renewal?(:renewal_notify) && owner

    Quotes::Delivery.new(quote, owner).deliver!
    { 'sent' => true, 'sent_at' => Time.current.iso8601 }
  rescue Quotes::Delivery::Error, ActiveRecord::RecordInvalid => e
    { 'sent' => false, 'send_error' => e.message.first(200) }
  end

  def task!(data)
    CaseTask.create!(account: @contract.account, assignee: owner, case_ticket_id: data['ticket_id'],
                     contact_id: @contract.contact_id, organization_id: @contract.organization_id,
                     title: "Renovar «#{@contract.title}» de #{@contract.client_name} (vence en #{left_days} días)".first(255),
                     due_at: [@today + 3, @contract.ends_on].min.in_time_zone.change(hour: 10), description: task_text(data))
  end

  def task_text(data)
    lines = ["El contrato termina el #{@contract.ends_on.strftime('%d/%m/%Y')}#{' y se renueva solo' if @contract.auto_renew}."]
    lines << if data['sent']
               'Ya le mandamos la cotización de renovación: confirma que la recibió y que la autorice.'
             elsif data['quote_id']
               "La cotización de renovación está lista; mándasela (#{data['send_error'] || 'no se envió sola'})."
             else
               'Contáctalo para renovar.'
             end
    lines.join(' ')
  end
end
