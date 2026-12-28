# Soporte eficiente · F8, Cotizaciones: «no puedo mandarla», «no le llegó», «no sale el PDF», «no me deja editarla». Lee lo que ya
# deciden Quotes::{Delivery,Pdf,PriceGuard} y Quote, sin mandar ni cambiar nada:
#   …call(quote: 'COT-0012', about: 'no sale el PDF')   → esa cotización (con «PDF» en el texto prueba a generarlo)
#   …call(customer: 'Acme')                             → la última de ese cliente · …call → cómo van las que ve
class Support::Checks::Rules::Quotes < Support::Checks::Rules::Base
  MODULE_KEY = 'quotes'.freeze
  WHERE = 'Ventas › Cotizaciones › %<folio>s'.freeze
  CLOSED = { 'won' => 'ganada', 'lost' => 'perdida', 'cancelled' => 'cancelada', 'postponed' => 'pospuesta' }.freeze

  def call(quote: nil, customer: nil, about: nil)
    raise ArgumentError, 'Tu rol no entra a Cotizaciones: pídeselo al Administrador.' unless @grant.case_area_allowed?

    @about = about.to_s
    @quote = find_quote(quote, customer)
    return report('Tus cotizaciones', overview) unless @quote

    report("La cotización #{@quote.folio}", [state_findings, delivery_findings, pdf_findings, price_finding])
  end

  private

  def scope = @grant.quotes(@account.quotes.not_orders)
  def where = format(WHERE, folio: @quote.folio)

  def find_quote(folio, customer)
    return by_folio(folio) if folio.present?
    return if customer.blank?

    of_client(scope, customer).order(updated_at: :desc).first ||
      raise(ArgumentError, "No encontré cotizaciones de «#{customer}» entre las que ves. Dime el folio (COT-0001).")
  end

  # «COT-0012», «12» o «COT-0012 v2»; sin versión, la más nueva.
  def by_folio(text)
    number, version = text.to_s.match(/(\d+)(?:\s*v\s*(\d+))?/i)&.captures
    found = scope.where(number: number)
    found = found.where(version: version) if version
    (number && found.order(:version).last) ||
      raise(ArgumentError, "No encontré la cotización «#{text}» entre las que ves. Si es de otra persona, tu rol solo te enseña las tuyas.")
  end

  def overview
    counts = scope.group(:status).count
    return [finding('none', 'ok', 'No tienes cotizaciones a la vista')] if counts.empty?

    expired = scope.expired.count
    [finding('overview', 'ok', "#{counts.values.sum} cotizaciones: #{counts['draft'].to_i} en borrador y #{counts['sent'].to_i} enviadas",
             detail: ("#{expired} enviadas ya pasaron su vigencia." if expired.positive?),
             action: 'Dime el folio (COT-0001) o el cliente y la reviso a fondo.'), pdf_off]
  end

  # ---- su estado ----
  def state_findings
    [closed_finding, readonly_finding, expired_finding, empty_finding, viewed_finding]
  end

  def closed_finding
    return if @quote.editable?

    finding('closed', 'warn', "Está #{CLOSED[@quote.status]}: así ya no se puede editar",
            detail: 'Solo se edita una cotización en borrador o enviada.', action: 'Ábrela y dale «Nueva versión».', where: where)
  end

  def readonly_finding
    return if sales_writer? || (@quote.origin_ticket && @grant.case_writable?(@quote.origin_ticket))

    finding('read_only', 'fail', 'Tu rol puede ver cotizaciones, pero no cambiarlas', action: 'Pídele al Administrador acceso a Ventas en tu rol.',
                                                                                      where: 'Ajustes › Roles')
  end

  def expired_finding
    return unless @quote.expired?

    finding('expired', 'warn', "Su vigencia terminó el #{day(@quote.valid_until)}",
            detail: 'La liga sigue abriendo y el cliente todavía puede aceptarla.', action: 'Si los precios siguen igual, cámbiale la vigencia.',
            where: where)
  end

  def empty_finding
    return unless @quote.items.empty?

    finding('empty', 'warn', 'No tiene partidas: saldría en ceros', action: 'Agrégale al menos un producto o servicio.',
                                                                    where: where)
  end

  def viewed_finding = @quote.viewed_at && finding('viewed', 'ok', "El cliente ya la abrió, el #{at(@quote.viewed_at)}")

  # ---- cómo se mandó ----
  def delivery_findings
    @message = message_with(@quote.public_token, @quote.contact_id)
    return [message_finding(@message, "La cotización #{@quote.folio}")] if @message

    conversation = Quotes::Delivery.new(@quote, @user).latest_conversation
    [(conversation ? not_sent_finding : no_conversation), closed_window(conversation, 'la mandas')]
  end

  def no_conversation
    finding('no_conversation', 'fail', 'No se puede mandar desde aquí: el cliente no tiene ninguna conversación',
            detail: 'La liga se manda por su conversación más reciente, y no hay ninguna.',
            action: 'Dale «Copiar enlace» y envíaselo por otro medio, o escríbele primero.', where: where)
  end

  def not_sent_finding
    if @quote.draft?
      return finding('draft', 'fail', 'Sigue en borrador: todavía no se le ha mandado al cliente', action: 'Ábrela y dale «Enviar al cliente».',
                                                                                                   where: where)
    end

    finding('sent_elsewhere', 'warn', "Está como #{@quote.sent? ? 'enviada' : CLOSED[@quote.status]}, pero no hay ningún mensaje con su liga",
            detail: 'Se le cambió el estado a mano o se le compartió la liga por otro medio.',
            action: 'Si no le llegó, dale «Enviar al cliente».', where: where)
  end

  # ---- el PDF ----
  def pdf_findings
    return [pdf_off] unless Quotes::Pdf.available?
    return [(missing_pdf if @message && !@message.failed? && @message.attachments.none?)] unless @about.match?(/pdf/i)

    try_pdf
  end

  def try_pdf
    Quotes::Pdf.new(@quote).render
    [finding('pdf_ok', 'ok', 'Probé a generar su PDF y sí sale', where: where)]
  rescue Quotes::Pdf::Error, ActionView::Template::Error, SystemCallError => e
    Rails.logger.warn("[Support] PDF de la cotización #{@quote.id}: #{e.class} #{e.message}")
    [finding('pdf_failed', 'fail', 'Probé a generar su PDF y falló',
             detail: 'Mientras, la liga sí funciona: el cliente la ve y la acepta ahí.',
             action: 'Prueba con otro formato de cotización; si también falla, levanta un caso a soporte.', where: where)]
  end

  def pdf_off
    return if Quotes::Pdf.available?

    finding('pdf_off', 'fail', 'El servidor no puede generar PDF en este momento',
            detail: 'No es algo que tú hayas hecho. Las cotizaciones salen solo con su liga, sin el PDF adjunto.',
            action: 'Levanta un caso a soporte.')
  end

  def missing_pdf
    finding('sent_without_pdf', 'warn', 'Se mandó solo con la liga, sin el PDF adjunto',
            detail: 'Al mandarla no se pudo generar el PDF.', action: 'Descárgalo desde la cotización y mándaselo.', where: where)
  end

  # ---- el precio ----
  def price_finding
    return unless @about.match?(/precio/i)

    fixed = @quote.items.includes(:catalog_item).filter_map(&:catalog_item).reject { |item| Quotes::PriceGuard.can_change?(@grant, item) }
    return if fixed.empty?

    finding('fixed_price', 'fail', "No puedes cambiar el precio de #{fixed.uniq.first(3).map { |item| "«#{item.name}»" }.to_sentence(locale: :es)}",
            detail: 'Tienen precio fijo y tu rol no trae «Cambiar precios».',
            action: 'Pídele al Administrador ese permiso, o que marque el producto con «Precio variable».', where: 'Ajustes › Roles')
  end
end
