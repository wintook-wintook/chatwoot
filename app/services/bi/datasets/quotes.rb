# frozen_string_literal: true

# Tablero de control — cotizaciones: % de aceptación (como Quotes::Summary, pero en el periodo pedido) y las enviadas
# sin respuesta (la lista del «quién»). Solo las cotizaciones que el rol deja ver (Access::Grant#quotes).
class Bi::Datasets::Quotes < Bi::Datasets::Base
  WAITING_DAYS = 3

  def measure(metric, range, filters)
    case metric.key
    when 'quotes.acceptance_rate'
      decided = scope(filters).where(status: %w[won lost], decided_at: range)
      number(percent(decided.won.count, decided.count))
    when 'quotes.waiting' then number(waiting(filters).count)
    end
  end

  def breakdown(metric, _dim, range, filters)
    return by_user(waiting(filters).group(:assignee_id).count) if metric.key == 'quotes.waiting'

    decided = scope(filters).where(status: %w[won lost], decided_at: range)
    won = decided.won.group(:assignee_id).count
    by_user(decided.group(:assignee_id).count.to_h { |id, total| [id, percent(won[id].to_i, total)] }.compact)
  end

  def rows(_metric, filters)
    waiting(filters).includes(:assignee, :organization, :contact).order(:sent_at).limit(LIST_LIMIT).map { |quote| quote_row(quote) }
  end

  private

  def quote_row(quote)
    days = quote.sent_at ? (ctx.today - quote.sent_at.to_date).to_i : nil
    { label: "#{quote.folio} · #{(quote.organization || quote.contact)&.name}", value: quote.total.to_f, currency: quote.currency,
      detail: [quote.assignee&.name, days && I18n.t('bi.days', n: days)].compact.join(' · '),
      path: "#{base_path}/tickets/quotes/#{quote.id}", assignee_id: quote.assignee_id }
  end

  def scope(filters)
    quotes = ctx.grant.quotes(@account.quotes)
    ids = seller_ids(filters)
    ids ? quotes.where(assignee_id: ids) : quotes
  end

  def waiting(filters) = scope(filters).sent.where(sent_at: ...WAITING_DAYS.days.ago)
end
