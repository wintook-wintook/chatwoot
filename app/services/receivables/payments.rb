# frozen_string_literal: true

# Cobranza › «Registrar pago»: lo que se cobra de una cuenta que nació en Kontrolya (fuente «kontrolya»: un hito de
# cotización o un pedido de ruta que el chofer dejó a crédito). Esas cuentas no vienen en el Excel de la cartera, así que
# el corte no las cierra: se cierran aquí. Abono → baja el saldo; en cero → pagada (y su hito, si lo tiene, también).
# El comprobante es opcional (se guarda en el movimiento).
module Receivables::Payments
  METHODS = %w[cash transfer card check other].freeze

  class Invalid < StandardError; end

  module_function

  def own?(receivable) = receivable.source == Quotes::MilestoneReceivable::SOURCE

  # details: payment_method, paid_on, note, receipt (todos opcionales).
  def record!(receivable, user:, amount:, **details)
    amount = validated_amount!(receivable, amount)
    Receivable.transaction do
      balance = (receivable.balance - amount).round(2)
      paid = balance <= 0
      receivable.update!(balance: [balance, 0].max, status: paid ? 'paid' : 'open', paid_at: (Time.current if paid), claimed_at: nil)
      event = ReceivableEvent.create!(event_attrs(receivable, user, amount, details).merge(kind: paid ? 'paid' : 'payment'))
      event.receipt.attach(details[:receipt]) if details[:receipt].present?
      close_milestone(receivable) if paid
      event
    end
  end

  def event_attrs(receivable, user, amount, details)
    { account_id: receivable.account_id, receivable: receivable, amount: amount, user_id: user&.id,
      payment_method: details[:payment_method].to_s.presence_in(METHODS) || 'other',
      paid_on: details[:paid_on].presence || Date.current, note: details[:note].to_s.squish.first(250).presence }
  end

  def validated_amount!(receivable, amount)
    raise Invalid, I18n.t('collections.payments.not_own') unless own?(receivable)
    raise Invalid, I18n.t('collections.payments.already_paid') unless receivable.status == 'open' && receivable.balance.positive?

    value = parse(amount)
    raise Invalid, I18n.t('collections.payments.bad_amount') unless value.positive?
    raise Invalid, I18n.t('collections.payments.too_much', balance: receivable.balance.to_f) if value > receivable.balance

    value
  end

  def parse(amount)
    BigDecimal(amount.to_s.delete(',').presence || '0').round(2)
  rescue ArgumentError
    raise Invalid, I18n.t('collections.payments.bad_amount')
  end

  def close_milestone(receivable)
    QuoteMilestone.where(receivable_id: receivable.id, status: 'due').find_each { |m| m.update!(status: 'paid', paid_at: Time.current) }
  end

  def event_json(event)
    { id: event.id, kind: event.kind, amount: event.amount.to_f, payment_method: event.payment_method, paid_on: event.paid_on,
      note: event.note, user: event.user&.name, created_at: event.created_at,
      receipt: receipt_json(event) }
  end

  def receipt_json(event)
    return unless event.receipt.attached?

    { name: event.receipt.filename.to_s, url: Rails.application.routes.url_helpers.rails_blob_url(event.receipt, only_path: true) }
  end
end
