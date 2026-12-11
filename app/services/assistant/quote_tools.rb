# frozen_string_literal: true

# Asistente (Dali) — cotizaciones hablando.
#
#   search_catalog(query)          → productos y servicios del Catálogo con su precio
#   list_quotes(contact_id | organization_id | status) → las cotizaciones que el usuario ve
#   propose_create_quote           → tarjeta con cliente, partidas, moneda, totales y
#                                    oportunidad; al confirmar se crea en borrador
#                                    (Assistant::QuoteRunner, con Quotes::Builder)
#   propose_send_quote(quote_id)   → tarjeta; al confirmar se manda por la conversación más
#                                    reciente del cliente (Quotes::Delivery)
#
# Crear pide Ventas con permiso de escribir y un contacto que el usuario ve. Quien no ve
# montos (Access::Grant#quote_amounts_visible?) no los recibe en las cotizaciones ajenas.
# Se incluye en Assistant::Tools.
module Assistant::QuoteTools
  include Assistant::QuoteCurrency
  include Assistant::QuoteChecks

  QUOTE_READ_TOOLS = %w[search_catalog list_quotes].freeze
  QUOTE_PROPOSAL_TOOLS = %w[propose_create_quote propose_send_quote].freeze
  CATALOG_LIMIT = 8
  CATALOG_SCAN = 2000
  CATALOG_STOPWORDS = %w[de del la las los el un una unos unas para con por y].freeze
  MAX_ITEMS = 30

  # Palabra por palabra, sin acentos ni plurales («mantenimientos preventivos» encuentra
  # «Mantenimiento preventivo A/C»); primero los que traen más palabras.
  def tool_search_catalog(args)
    raise ArgumentError, 'No tienes acceso al Catálogo.' unless @grant.catalog_readable?

    scored = catalog_matches(catalog_stems(args['query'])).first(CATALOG_LIMIT)
    result = { items: scored.map { |(item, _)| catalog_ref(item) }, currency: quote_settings.default_currency }
    result[:note] = Assistant::QuoteChecks::CATALOG_CHOOSE if catalog_choice?(scored)
    result
  end

  def tool_list_quotes(args)
    scope = @grant.quotes(@account.quotes.not_orders).includes(:contact).order(created_at: :desc)
    scope = scope.where(contact_id: contacts.find(args['contact_id']).id) if args['contact_id'].present?
    scope = scope.where(contact_id: contacts.where(organization_id: args['organization_id']).select(:id)) if args['organization_id'].present?
    scope = scope.where(status: Quote::OPEN_STATUSES) if args['status'] == 'open'
    { quotes: scope.limit(Assistant::Tools::LIST_LIMIT).map { |quote| quote_ref(quote) } }
  end

  # Partidas del modelo (o de la tarjeta) → las que se guardan. Las del catálogo toman su
  # nombre, unidad y precio (si no se dio otro); las libres necesitan descripción y precio.
  # currency: la de la cotización (Assistant::QuoteCurrency convierte las del catálogo en otra moneda).
  def quote_items(raw, currency = nil)
    draft = quote_draft(currency)
    rows = Array(raw).first(MAX_ITEMS).map do |item|
      source = role_item(item.to_h.stringify_keys)
      in_currency(quote_item(source, draft), source, draft)
    end
    raise ArgumentError, 'La cotización necesita al menos una partida.' if rows.empty?

    rows
  end

  # --- propuestas --------------------------------------------------------------------
  def prepare_create_quote(args)
    raise ArgumentError, 'No tienes permiso para crear cotizaciones (Ventas).' unless @grant.writable?(:sales)

    contact = contacts.find(args['contact_id']) # el cliente ya lo revisó Assistant::ClientChecks
    currency = args['currency'].to_s.upcase.presence || quote_settings.default_currency
    items = quote_items(args['items'], currency)
    opportunity = quote_opportunity(contact, args['opportunity_id'])
    payload = { 'contact_id' => contact.id, 'items' => items, 'currency' => currency, 'notes' => args['notes'].to_s,
                'opportunity_id' => opportunity&.id, 'create_opportunity' => opportunity.nil? && quote_settings.quotes_require_opportunity }
    [payload, quote_labels(contact, items, currency, opportunity, payload['create_opportunity'])]
  end

  def prepare_send_quote(args)
    quote = @grant.quotes(@account.quotes).find(args['quote_id'])
    raise ArgumentError, "La cotización #{quote.folio} ya no está abierta." unless quote.live?

    [{ 'quote_id' => quote.id }, { 'rows' => [['QUOTE', quote.folio], ['CLIENT', quote.contact && client_name(quote.contact)]] }]
  end

  private

  def quote_settings
    @quote_settings ||= CaseSetting.for_account(@account)
  end

  def quote_ref(quote)
    ref = { id: quote.id, folio: quote.folio, status: quote.status, contact: quote.contact&.name,
            created_at: local(quote.created_at), valid_until: quote.valid_until&.to_s }
    return ref unless @grant.quote_amounts_visible?(quote)

    ref.merge(net_total: quote.net_total.to_f, total: quote.total.to_f, currency: quote.currency)
  end

  def quote_item(item, draft = nil)
    catalog = item_catalog(item)
    description = item['description'].presence || catalog&.name
    raise ArgumentError, 'Cada partida necesita descripción o un producto del catálogo.' if description.blank?

    { 'catalog_item_id' => catalog&.id, 'description' => description.to_s.first(500), 'kind' => catalog&.kind,
      'unit' => item['unit'].presence || catalog&.unit, 'quantity' => item_quantity(item),
      'unit_price' => item_price(item, catalog, description, draft), 'discount_percent' => item['discount_percent'].to_f.clamp(0, 100),
      'tax_percent' => item_tax(catalog) }.merge(catalog_taxes(catalog))
      .merge('components' => catalog ? catalog.quote_components(item_quantity(item)) : []) # el kit, desglosado
  end

  # Puntos: [palabras encontradas, de ellas las que están en el nombre] (2026-12-10: «limpieza facial profunda»
  # empataba con «Facial hidratante» porque su descripción dice «limpieza… profunda»).
  def catalog_matches(stems)
    scored = @account.catalog_items.sellable.limit(CATALOG_SCAN).filter_map do |item|
      text = GlobalSearch.normalize([item.name, item.sku, item.description].join(' '))
      name = GlobalSearch.normalize("#{item.name} #{item.sku}")
      hits = stems.count { |stem| text.include?(stem) }
      [item, [hits, stems.count { |stem| name.include?(stem) }]] if hits.positive?
    end
    scored.sort_by { |(item, score)| [-score[0], -score[1], item.name] }
  end

  def catalog_stems(query)
    words = GlobalSearch.normalize(query).split.reject { |w| w.length < 2 || CATALOG_STOPWORDS.include?(w) }
    words.map { |w| w.length > 4 ? w.sub(/(es|s)\z/, '') : w }.uniq
  end

  def item_quantity(item) = [item['quantity'].to_f, 0.01].max

  # El impuesto elegido y las retenciones del producto (Productos y servicios › Parámetros).
  def catalog_taxes(catalog)
    return { 'tax_rate_id' => nil, 'withholdings' => [], 'extra_taxes' => [] } unless catalog

    { 'tax_rate_id' => catalog.effective_tax_rate&.id, 'withholdings' => catalog.quote_withholdings,
      'extra_taxes' => catalog.quote_extra_taxes } # Migración CRM Zeus: IEPS…
  end

  # El impuesto del producto (Productos y servicios › Parámetros); sin producto, el de por omisión.
  def item_tax(catalog) = (catalog ? catalog.quote_tax_percent : quote_settings.default_tax_percent).to_f

  # La oportunidad abierta que se pidió o, si no, la más reciente abierta del cliente.
  def quote_opportunity(contact, id)
    open = cases.commercial.where(contact_id: contact.id).where.not(status: %i[closed cancelled])
    return open.find(id) if id.present?

    open.order(updated_at: :desc).first
  end

  def quote_labels(contact, items, currency, opportunity, create_opportunity)
    withhold = Quotes::Withholdings.for_contact(contact)
    totals = card_totals(items, withhold)
    opp = opportunity ? "#{opportunity.folio} · #{opportunity.title}" : (create_opportunity && I18n.t('assistant.quotes.new_opportunity'))
    { 'rows' => [['CLIENT', client_name(contact)], ['OPPORTUNITY', opp]].select(&:last),
      'items' => items, 'currency' => currency, 'totals' => totals, 'apply_withholdings' => withhold }
  end
end
