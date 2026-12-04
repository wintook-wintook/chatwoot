# frozen_string_literal: true

# Venta en ruta › Repartos: armar el reparto del día, la liga del chofer, cada entrega y la liquidación.
#   create!(account, user, attrs)   attrs: run_on, asset_id, driver_id, quote_ids — los pedidos «por surtir» pasan a «en reparto»
#   send_link!(run, user)    le manda al chofer su liga por WhatsApp (CustomerNotice)
#   mark!(stop, attrs)       delivered | partial | returned, cobro (cash | transfer | credit) y firma; a crédito → Cobranza
#   summary(run)             llevó, entregó, regresó, cobrado por forma de pago, a crédito y la diferencia de efectivo
#   settle!(run, cash_counted:, by:)   lo no entregado regresa a «por surtir»; el reparto queda liquidado
module RouteSales::Runs
  module_function

  def create!(account, user, attrs)
    ids = Array(attrs[:quote_ids]).map(&:to_i)
    quotes = account.quotes.where(id: ids, order_status: 'to_fulfill').index_by(&:id)
    raise ArgumentError, I18n.t('route_sales.errors.no_orders') if quotes.empty?

    DeliveryRun.transaction do
      run = account.delivery_runs.create!(run_on: attrs[:run_on], customer_asset_id: attrs[:asset_id].presence,
                                          driver_id: attrs[:driver_id].presence, created_by: user)
      ids.select { |id| quotes[id] }.each_with_index { |id, i| add_stop(run, quotes[id], i) }
      run
    end
  end

  def add_stop(run, quote, position)
    run.stops.create!(account: run.account, quote: quote, position: position)
    quote.update!(order_status: 'in_delivery')
  end

  # La liga del chofer es fija (RouteSales::DriverLink); sin chofer, la del reparto.
  def url(run) = run.driver ? RouteSales::DriverLink.url(run.driver) : "#{ENV.fetch('FRONTEND_URL', '')}/reparto/#{run.token}"

  def send_link!(run, user)
    raise ArgumentError, I18n.t('route_sales.errors.no_driver') unless run.driver

    text = I18n.t('route_sales.driver_link', name: run.driver.name.to_s.split.first, date: run.run_on.strftime('%d/%m/%Y'),
                                             count: run.stops.size, url: url(run))
    result = CustomerNotice.new(run.account, run.driver, sender: user).deliver(text)
    run.update!(sent_at: Time.current) if %i[sent template].include?(result)
    result
  end

  ORDER_AFTER = { 'delivered' => 'delivered', 'partial' => 'partial' }.freeze

  def mark!(stop, attrs)
    status = attrs[:status].to_s
    raise ArgumentError, I18n.t('route_sales.errors.closed') unless stop.delivery_run.open?
    raise ArgumentError, I18n.t('route_sales.errors.bad_status') unless DeliveryStop::STATUSES.include?(status)

    stop.update!(stop_attributes(status, attrs))
    stop.quote.update!(order_status: ORDER_AFTER[status] || 'in_delivery')
    to_collections(stop) if stop.payment_method == 'credit' && status != 'returned'
    stop
  end

  def stop_attributes(status, attrs)
    { status: status, collected: attrs[:collected].to_d, payment_method: attrs[:payment_method].presence,
      received_by: attrs[:received_by].to_s.first(120).presence, note: attrs[:note].to_s.first(300).presence,
      signature: attrs[:signature].presence, delivered_at: marked_at(attrs[:marked_at]) }
  end

  # La hora en que el chofer la marcó en su celular (quizá sin señal); nunca en el futuro ni de hace más de 2 días.
  def marked_at(value)
    time = Time.zone.parse(value.to_s) if value.present?
    time&.between?(2.days.ago, Time.current) ? time : Time.current
  rescue ArgumentError
    Time.current
  end

  # A crédito: lo que no se cobró queda en Cobranza, con fuente propia (como los hitos).
  def to_collections(stop)
    quote = stop.quote
    owed = (quote.total - stop.collected).round(2)
    return if owed <= 0

    customer = Quotes::MilestoneReceivable.receivable_customer(quote)
    receivable = quote.account.receivables.find_or_initialize_by(receivable_customer: customer, folio: quote.folio.to_s.first(60))
    receivable.assign_attributes(source: Quotes::MilestoneReceivable::SOURCE, issued_on: Date.current, due_on: Date.current + 30,
                                 total: owed, balance: owed, currency: quote.currency, status: 'open')
    new_record = receivable.new_record?
    receivable.save!
    ReceivableEvent.create!(account_id: receivable.account_id, receivable: receivable, kind: 'new', amount: owed) if new_record
  end

  def summary(run)
    stops = run.stops.includes(quote: :contact).to_a
    counts = DeliveryStop::STATUSES.index_with { |s| stops.count { |stop| stop.status == s } }
    { orders: stops.size, total: stops.sum { |s| s.quote.total }.to_f, delivered: counts['delivered'], partial: counts['partial'],
      returned: counts['returned'], pending: counts['pending'] }.merge(money(run, stops))
  end

  def money(run, stops)
    cash = collected(stops, 'cash')
    credit = stops.select { |s| s.payment_method == 'credit' }.sum { |s| s.quote.total - s.collected }.to_f
    counted = run.cash_counted&.to_f
    { cash: cash, transfer: collected(stops, 'transfer'), credit: credit, cash_counted: counted,
      difference: counted && (counted - cash).round(2), last_report_at: run.last_report_at, maybe_unsent: maybe_unsent?(run),
      expenses: driver_expenses(run) }
  end

  REPORT_FRESH = 30.minutes

  def unmarked(run) = run.stops.where(status: 'pending').count

  def maybe_unsent?(run)
    run.driver_id.present? && unmarked(run).positive? && (run.last_report_at.nil? || run.last_report_at < REPORT_FRESH.ago)
  end

  # Los viáticos del chofer ese día (Control de viáticos), para verlos al liquidar.
  def driver_expenses(run)
    return 0.0 unless run.driver_id

    run.account.travel_expenses.counted.where(contact_id: run.driver_id, spent_on: run.run_on).sum(:amount).to_f
  end

  def collected(stops, method) = stops.select { |s| s.payment_method == method }.sum(&:collected).to_f

  BACK_TO_FULFILL = %w[pending returned].freeze

  # force: liquidar aunque quizá el chofer tenga entregas sin enviar (hay entregas sin marcar y no reporta hace rato:
  # pudo marcarlas sin señal y aún no llegan).
  def settle!(run, cash_counted:, by:, force: false)
    raise ArgumentError, I18n.t('route_sales.errors.closed') unless run.open?
    raise ArgumentError, I18n.t('route_sales.errors.driver_pending', n: unmarked(run)) if maybe_unsent?(run) && !force

    DeliveryRun.transaction do
      run.stops.includes(:quote).find_each do |stop|
        stop.quote.update!(order_status: 'to_fulfill') if BACK_TO_FULFILL.include?(stop.status)
      end
      run.update!(status: 'settled', cash_counted: cash_counted.presence&.to_d, settled_at: Time.current, settled_by: by)
    end
    summary(run.reload)
  end
end
