# frozen_string_literal: true

# Plan-Organizador-Sectores F1.6 (C-HITOS) — el esquema de cobro de una cotización: anticipo, avances y finiquito.
#   save!(quote, rows)   reemplaza los hitos que aún no vencen (los ya cobrados o por cobrar se quedan)
#   quote_won(quote)     al aceptarla: los de «al aceptar» vencen (Quotes::StatusService)
#   daily(account)       los de «en fecha» que ya llegaron vencen; lo pagado en Cobranza se refleja (Quotes::MilestonesJob)
#   due!(milestone)      vence: aviso al cliente con la liga de su cotización y entra a Cobranza (Receivable «kontrolya»)
#   pay!(milestone)      pagado a mano (y su Receivable queda pagado)
# Solo con la capacidad «milestones». El monto de un hito por % sale del total de la cotización.
module Quotes::Milestones
  TEMPLATES = {
    'half' => [['Anticipo', 50, 'on_accept'], ['Finiquito', 50, 'manual']],
    'three' => [['Anticipo', 30, 'on_accept'], ['Avance', 40, 'manual'], ['Finiquito', 30, 'manual']]
  }.freeze

  module_function

  def on?(account) = account.capability?(:milestones)

  # Los ya vencidos o pagados se quedan (y sus renglones se ignoran); los pendientes se reemplazan.
  def save!(quote, rows)
    Quote.transaction do
      quote.milestones.pending.destroy_all
      kept = quote.milestones.pluck(:id).map(&:to_s)
      start = kept.any? ? quote.milestones.maximum(:position).to_i + 1 : 0
      fresh(rows, kept).each_with_index { |row, i| quote.milestones.create!(attributes(quote, row).merge(position: start + i)) }
    end
    quote.milestones.reload
  end

  def fresh(rows, kept) = Array(rows).map { |row| row.to_h.stringify_keys }.reject { |row| kept.include?(row['id'].to_s) }

  def attributes(quote, row)
    percent = row['percent'].presence&.to_d
    amount = percent ? (quote.total.to_d * percent / 100).round(2) : row['amount'].to_d
    { account_id: quote.account_id, label: row['label'].to_s.squish.first(120), percent: percent, amount: amount,
      due_kind: QuoteMilestone::DUE_KINDS.include?(row['due_kind']) ? row['due_kind'] : 'manual',
      due_on: row['due_on'].presence }
  end

  def template(key) = TEMPLATES.fetch(key.to_s, []).map { |l, p, d| { 'label' => l, 'percent' => p, 'due_kind' => d } }

  def quote_won(quote)
    return unless on?(quote.account)

    quote.milestones.pending.where(due_kind: 'on_accept').find_each { |m| due!(m) }
  rescue StandardError => e
    Rails.logger.error("[Quotes::Milestones] cotización #{quote.id}: #{e.message}")
  end

  def daily(account, today = Date.current)
    return unless on?(account)

    QuoteMilestone.joins(:quote).where(account_id: account.id, status: 'pending', due_kind: 'on_date')
                  .where(quotes: { status: Quote.statuses[:won] }).where(due_on: ..today).find_each { |m| due!(m) }
    sync_paid(account)
  end

  # Lo que ya se pagó en Cobranza (por la importación o a mano) queda pagado aquí.
  def sync_paid(account)
    QuoteMilestone.where(account_id: account.id, status: 'due').where.not(receivable_id: nil).includes(:receivable).find_each do |m|
      m.update!(status: 'paid', paid_at: m.receivable.paid_at || Time.current) if m.receivable&.status == 'paid'
    end
  end

  def due!(milestone, actor: nil)
    return milestone unless milestone.pending?

    quote = milestone.quote
    receivable = Quotes::MilestoneReceivable.create!(milestone, quote)
    result = CustomerNotice.new(quote.account, quote.contact, sender: actor || quote.assignee).deliver(notice(milestone, quote))
    milestone.update!(status: 'due', receivable: receivable, notified_at: result == :sent ? Time.current : nil)
    task!(milestone, quote, result) unless result == :sent
    milestone
  end

  def pay!(milestone)
    milestone.update!(status: 'paid', paid_at: Time.current)
    receivable = milestone.receivable
    return milestone unless receivable&.status == 'open'

    balance = receivable.balance
    receivable.update!(status: 'paid', balance: 0, paid_at: Time.current)
    ReceivableEvent.create!(account_id: receivable.account_id, receivable: receivable, kind: 'paid', amount: balance)
    milestone
  end

  def notice(milestone, quote)
    I18n.with_locale(quote.account.locale.presence || I18n.default_locale) do
      I18n.t('milestones.notice', name: quote.contact&.name.to_s.split.first.to_s, label: milestone.label, folio: quote.folio,
                                  amount: money(milestone.amount, quote.currency), url: Quotes::Serializer.public_url(quote))
    end
  end

  # Sin poder avisar (sin conversación o ventana cerrada), una persona lo hace.
  def task!(milestone, quote, result)
    I18n.with_locale(quote.account.locale.presence || I18n.default_locale) do
      CaseTask.create!(account: quote.account, assignee: quote.assignee, case_ticket_id: quote.opportunity_id || quote.origin_ticket_id,
                       contact_id: quote.contact_id, organization_id: quote.organization_id,
                       title: I18n.t('milestones.task', label: milestone.label, folio: quote.folio).first(255),
                       due_at: 1.day.from_now.change(hour: 10),
                       description: "#{I18n.t("purchases.notice_result.#{result}")}\n\n#{notice(milestone, quote)}")
    end
  end

  def money(value, currency) = "#{ActiveSupport::NumberHelper.number_to_currency(value, unit: '$', precision: 2)} #{currency}"

  def json(milestone)
    { id: milestone.id, position: milestone.position, label: milestone.label, percent: milestone.percent&.to_f,
      amount: milestone.amount.to_f, due_kind: milestone.due_kind, due_on: milestone.due_on, status: milestone.status,
      notified_at: milestone.notified_at, paid_at: milestone.paid_at, receivable_id: milestone.receivable_id }
  end
end
