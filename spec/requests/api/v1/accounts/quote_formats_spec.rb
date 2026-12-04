# frozen_string_literal: true

require 'rails_helper'

# Cotizaciones › Formatos — varios formatos por empresa, bloques, datos de la empresa, vista previa y PDF.
RSpec.describe 'Quote Formats API' do
  let(:account) { create(:account) }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:url)     { "/api/v1/accounts/#{account.id}/quote_formats" }
  let(:headers) { admin.create_new_auth_token }
  let(:contact) { create(:contact, account: account, name: 'Dora Elizabeth') }

  def quote_with_items(attrs = {})
    quote = Quotes::Builder.new(account, admin).create!({ contact_id: contact.id }.merge(attrs))
    quote.items.create!(account: account, description: 'Instalación', quantity: 1, unit_price: 1000, tax_percent: 16)
    quote.recalculate!
    quote
  end

  it 'la primera vez crea el formato principal por omisión y regresa los datos de la empresa' do
    get url, headers: headers, as: :json
    body = response.parsed_body
    expect(body['formats'].size).to eq(1)
    expect(body['formats'].first).to include('is_default' => true)
    expect(body['formats'].first['settings']['blocks'].pluck('key')).to eq(QuoteFormat::BLOCKS)
    expect(body['can_edit']).to be(true)
  end

  it 'guarda solo lo que conoce, deja un solo formato por omisión y no borra el último' do
    get url, headers: headers, as: :json
    first = account.quote_formats.first
    post url, params: { quote_format: { name: 'Gobierno', is_default: true,
                                        settings: { brand: { color: '#112233', font: 'Comic Sans' }, hack: { x: 1 },
                                                    blocks: [{ key: 'items', on: true }, { key: 'header', on: false }] } } },
              headers: headers, as: :json
    format = account.quote_formats.find_by(name: 'Gobierno')
    expect(format.config['brand']).to include('color' => '#112233', 'font' => 'Inter')
    expect(format.settings).not_to have_key('hack')
    expect(format.config['blocks'].first(2)).to eq([{ 'key' => 'items', 'on' => true }, { 'key' => 'header', 'on' => false }])
    expect(first.reload.is_default).to be(false)

    delete "#{url}/#{format.id}", headers: headers, as: :json
    expect(first.reload.is_default).to be(true)
    delete "#{url}/#{first.id}", headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'la vista previa usa lo que está en pantalla, con los datos de la empresa y el total con letra' do
    patch "#{url}/company", params: { company: { legal_name: 'Kontrolya SA de CV', tax_id: 'KON010101AB1' } }, headers: headers, as: :json
    quote_with_items
    post "#{url}/preview", params: { settings: { totals: { amount_in_words: true }, intro: { text: 'Hola {{cliente}}' },
                                                 blocks: QuoteFormat::BLOCKS.map { |key| { key: key, on: true } } } },
                           headers: headers, as: :json
    html = response.parsed_body['html']
    expect(html).to include('Kontrolya SA de CV', 'KON010101AB1', 'Hola Dora Elizabeth', 'MIL CIENTO SESENTA PESOS 00/100 M.N.')
  end

  it 'alinea los bloques de texto (izquierda, centro, derecha o justificado) y descarta lo demás' do
    post url, params: { quote_format: { name: 'Alineado',
                                        settings: { intro: { text: 'Hola {{cliente}}' }, footer: { text: 'Gracias' },
                                                    blocks: [{ key: 'intro', on: true, align: 'justify' },
                                                             { key: 'items', on: true, align: 'right' },
                                                             { key: 'terms', on: true, align: 'diagonal' },
                                                             { key: 'footer', on: true }] } } },
              headers: headers, as: :json
    format = account.quote_formats.find_by(name: 'Alineado')
    expect(format.config['blocks'].first(4)).to eq([{ 'key' => 'intro', 'on' => true, 'align' => 'justify' },
                                                    { 'key' => 'items', 'on' => true }, { 'key' => 'terms', 'on' => true },
                                                    { 'key' => 'footer', 'on' => true }])
    expect(%w[intro terms footer client].map { |key| format.block_align(key) }).to eq(%w[justify left center left])
    expect(response.parsed_body['alignable']).to include('footer' => 'center')

    html = Quotes::Document.new(quote_with_items(quote_format_id: format.id)).then do |doc|
      ApplicationController.render(partial: 'quotes/document', locals: { doc: doc })
    end
    expect(html).to include('text-align: justify;"><p class="q-pre">Hola Dora Elizabeth', 'text-align: center;"><p class="q-pre">Gracias')
  end

  it 'junto al folio salen los datos del vendedor que pide el formato (el teléfono, el de su cuenta)' do
    admin.account_users.find_by(account: account).update!(phone: '+52 55 1234 5678')
    format = account.quote_formats.create!(name: 'Vendedor', settings: { header: { seller_fields: %w[name phone email bogus] },
                                                                         intro: { text: 'Llámeme al {{vendedor_telefono}}' },
                                                                         blocks: [{ key: 'header', on: true }, { key: 'intro', on: true }] })
    expect(format.config.dig('header', 'seller_fields')).to eq(%w[name phone email])
    html = I18n.with_locale(:es) do
      ApplicationController.render(partial: 'quotes/document', locals: { doc: Quotes::Document.new(quote_with_items(quote_format_id: format.id)) })
    end
    expect(html).to include(admin.name, 'Tel.: +52 55 1234 5678', "Correo: #{admin.email}", 'Llámeme al +52 55 1234 5678')

    # De fábrica solo el nombre, como antes.
    html = ApplicationController.render(partial: 'quotes/document',
                                        locals: { doc: Quotes::Document.new(quote_with_items, format: account.quote_formats.new(settings: {})) })
    expect(html).to include(admin.name)
    expect(html).not_to include('+52 55 1234 5678')
  end

  describe 'el logo por ancho' do
    # Con sus medidas ya tomadas (como las deja ActiveStorage al analizarla).
    def logo_blob(width, height)
      ActiveStorage::Blob.create_and_upload!(io: Rails.root.join('spec/assets/avatar.png').open, filename: 'logo.png',
                                             content_type: 'image/png',
                                             metadata: { 'identified' => true, 'analyzed' => true, 'width' => width, 'height' => height })
    end

    def header_html(size, position, blob, show_name: true)
      format = account.quote_formats.create!(name: size, settings: { brand: { logo_size: size, logo_position: position },
                                                                     header: { show_name: show_name },
                                                                     blocks: [{ key: 'header', on: true }] })
      format.logo.attach(blob)
      [format, ApplicationController.render(partial: 'quotes/document',
                                            locals: { doc: Quotes::Document.new(quote_with_items(quote_format_id: format.id), format: format) })]
    end

    it 'crece en proporción hasta el tope de alto: la banda llena el ancho y un logo cuadrado no' do
      format, html = header_html('full', 'left', logo_blob(2400, 400), show_name: false)
      expect(format.config['brand']['logo_size']).to eq('full')
      expect(html).to include('style="width: 100.0%; height: auto;"')
      expect(html).not_to include('<p class="q-company">') # la banda ya trae el nombre

      _, html = header_html('full', 'left', logo_blob(600, 600))
      expect(html).to include('style="width: 30.6%; height: auto;"', '<p class="q-company">') # 220 px de alto en 720 px de hoja
    end

    it 'a dos tercios va en su celda y los datos de la empresa bajan; un tamaño desconocido no se guarda' do
      patch "#{url}/company", params: { company: { legal_name: 'Kontrolya SA de CV' } }, headers: headers, as: :json
      _, html = header_html('two_thirds', 'right', logo_blob(1600, 400))
      expect(html).to include('<td style="width: 67%; padding-left: 14px; text-align: right;">', 'style="width: 100.0%; height: auto;"')
      expect(html.index('COT-')).to be < html.index('Kontrolya SA de CV')

      format = account.quote_formats.create!(name: 'Raro', settings: { brand: { logo_size: 'enorme' } })
      expect(format.config['brand']['logo_size']).to eq('medium')
    end

    it 'el diseñador recibe los px del logo para avisar si es chico' do
      get url, headers: headers, as: :json
      format = account.quote_formats.first
      post "#{url}/#{format.id}/logo", params: { logo: fixture_file_upload(Rails.root.join('spec/assets/avatar.png'), 'image/png') },
                                       headers: headers
      expect(response.parsed_body['formats'].first['logo_px']).to all(be_positive)
    end
  end

  it 'columnas Categoría (del catálogo) e Importe (cantidad × precio, sin descuento ni IVA) junto al Total' do
    item = account.catalog_items.create!(name: 'Kit GPS', price: 500, category: 'Equipos › GPS')
    format = account.quote_formats.create!(name: 'Con importe', settings: { blocks: [{ key: 'items', on: true }],
                                                                            items: { columns: %w[category amount discount] } })
    quote = Quotes::Builder.new(account, admin).create!({ contact_id: contact.id, quote_format_id: format.id })
    quote.items.create!(account: account, catalog_item: item, description: 'Kit GPS', quantity: 3, unit_price: 500,
                        discount_percent: 10, tax_percent: 16)
    quote.recalculate!
    html = I18n.with_locale(:es) do
      ApplicationController.render(partial: 'quotes/document', locals: { doc: Quotes::Document.new(quote.reload) })
    end
    expect(html).to include('Categoría', 'Equipos › GPS', 'Importe', '$1,500.00 MXN', 'Total', '$1,350.00 MXN')
  end

  it 'columnas calculadas: la fórmula sale por partida con su formato, la mal escrita no se guarda y la vista previa la marca' do
    item = account.catalog_items.create!(name: 'Kit GPS', price: 500, cost: 300)
    settings = { blocks: [{ key: 'items', on: true }],
                 items: { custom_columns: [{ label: 'Margen', formula: '(precio - costo) * cantidad', format: 'money', decimals: 0 },
                                           { label: 'Desc. %', formula: 'descuento', format: 'percent', decimals: 1 },
                                           { label: 'Vacía', formula: '  ' }] } }
    format = account.quote_formats.create!(name: 'Calculadas', settings: settings)
    expect(format.config.dig('items', 'custom_columns').pluck('label')).to eq(['Margen', 'Desc. %']) # sin fórmula no va

    quote = Quotes::Builder.new(account, admin).create!({ contact_id: contact.id, quote_format_id: format.id })
    quote.items.create!(account: account, catalog_item: item, description: 'Kit GPS', quantity: 3, unit_price: 500,
                        discount_percent: 10, tax_percent: 16)
    html = ApplicationController.render(partial: 'quotes/document', locals: { doc: Quotes::Document.new(quote.reload) })
    expect(html).to include('Margen', '$600 MXN', 'Desc. %', '10.0%')

    bad = { items: { custom_columns: [{ label: 'Mala', formula: 'cantidad * precioo' }] } }
    patch "#{url}/#{format.id}", headers: headers, as: :json, params: { quote_format: { settings: bad } }
    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error'].first).to include('Mala', 'precioo')

    post "#{url}/preview", headers: headers, as: :json,
                           params: { settings: { blocks: [{ key: 'items', on: true }],
                                                 items: { custom_columns: [{ label: 'Bien', formula: 'cantidad * precio' },
                                                                           { label: 'Mala', formula: 'precio /' }] } } }
    expect(response.parsed_body['formula_errors']).to eq([nil, 'La fórmula está incompleta.'])
    expect(response.parsed_body['html']).to include('Bien', 'Mala')
  end

  it 'duplicar: copia con el nombre escrito y lo que está en pantalla, o sin nada «… (copia)» con lo guardado' do
    format = account.quote_formats.create!(name: 'GMT', settings: { terms: { text: 'Condiciones GMT' } })
    post "#{url}/#{format.id}/duplicate", headers: headers, as: :json,
                                          params: { name: 'GMT Renta', settings: { terms: { text: 'Condiciones de renta' } } }
    expect(response).to have_http_status(:created)
    expect(account.quote_formats.find_by(name: 'GMT Renta').config.dig('terms', 'text')).to eq('Condiciones de renta')

    post "#{url}/#{format.id}/duplicate", headers: headers, as: :json
    expect(account.quote_formats.find_by(name: "GMT (#{I18n.t('quote_formats.copy')})").config.dig('terms', 'text')).to eq('Condiciones GMT')
    expect(format.reload.config.dig('terms', 'text')).to eq('Condiciones GMT')
  end

  it 'columnas en el orden guardado y ocultables (también Concepto, Precio y Total); los formatos de antes salen igual' do
    item = account.catalog_items.create!(name: 'Kit GPS', price: 500, category: 'Equipos')
    order = %w[category description custom_1 quantity price total]
    format = account.quote_formats.create!(name: 'Ordenado', settings: {
                                             blocks: [{ key: 'items', on: true }],
                                             items: { order: order, columns: %w[category description custom_1 quantity],
                                                      custom_columns: [{ key: 'custom_1', label: 'Doble', formula: 'cantidad * 2',
                                                                         format: 'number', decimals: 0 }] }
                                           })
    quote = Quotes::Builder.new(account, admin).create!({ contact_id: contact.id, quote_format_id: format.id })
    quote.items.create!(account: account, catalog_item: item, description: 'Kit GPS', quantity: 3, unit_price: 500, tax_percent: 16)
    doc = Quotes::Document.new(quote.reload)
    expect(doc.item_columns).to eq(%w[category description custom_1 quantity])
    html = I18n.with_locale(:es) { ApplicationController.render(partial: 'quotes/document', locals: { doc: doc }) }
    headers_in_html = html.scan(%r{<th[^>]*>([^<]*)</th>}).flatten.first(4)
    expect(headers_in_html).to eq(%w[Categoría Concepto Doble Cantidad])
    expect(html).not_to include('$500.00') # sin Precio ni Total

    legacy = account.quote_formats.create!(name: 'De antes', settings: { items: { columns: %w[sku tax] } })
    expect(legacy.config.dig('items', 'columns')).to eq(%w[sku description quantity price tax total])
  end

  it 'nombres propios de columnas y de los renglones de totales; vacío o desconocido = el de siempre' do
    format = account.quote_formats.create!(name: 'Nombres', settings: {
                                             blocks: [{ key: 'items', on: true }, { key: 'totals', on: true }],
                                             items: { labels: { description: 'Descripción', price: 'P. unitario', unit: ' ', nada: 'x' } },
                                             totals: { labels: { subtotal: 'Suma', total: 'Total a pagar', otro: 'x' } }
                                           })
    expect(format.settings.dig('items', 'labels')).to eq('description' => 'Descripción', 'price' => 'P. unitario')
    expect(format.settings.dig('totals', 'labels')).to eq('subtotal' => 'Suma', 'total' => 'Total a pagar')

    html = I18n.with_locale(:es) do
      ApplicationController.render(partial: 'quotes/document',
                                   locals: { doc: Quotes::Document.new(quote_with_items(quote_format_id: format.id)) })
    end
    expect(html).to include('Descripción', 'P. unitario', 'Cantidad', 'Suma', 'Total a pagar', 'Impuestos')
    expect(html).not_to include('Concepto', 'Subtotal')

    get url, headers: headers
    expect(response.parsed_body.dig('default_labels', 'totals', 'subtotal')).to be_present
    expect(response.parsed_body.dig('default_labels', 'columns', 'description')).to be_present
  end

  it 'Ver PDF: el PDF por hojas de lo que está en pantalla, sin guardar; el índice dice si el servidor lo soporta' do
    allow(Quotes::Pdf).to receive_messages(available?: true, paged?: true)
    allow_any_instance_of(Quotes::Pdf).to receive(:render).and_return('%PDF-1.4 prueba') # rubocop:disable RSpec/AnyInstance
    post "#{url}/pdf_preview", headers: headers, as: :json, params: { settings: { pages: { header: 'all' } } }
    expect(response.media_type).to eq('application/pdf')
    expect(response.body).to start_with('%PDF')

    get url, headers: headers
    expect(response.parsed_body).to include('pdf_paged' => true)
    expect(response.parsed_body.dig('pages', 'headers')).to eq(QuoteFormat::PAGE_HEADERS)
  end

  it 'la liga del cliente se ve con el formato de la cotización y su PDF sale con wkhtmltopdf' do
    format = account.quote_formats.create!(name: 'Simple', settings: { blocks: [{ key: 'items', on: true }],
                                                                       footer: { text: 'Gracias por su preferencia' } })
    quote = quote_with_items(quote_format_id: format.id)
    get "/cotizacion/#{quote.public_token}"
    expect(response.body).to include('Instalación')
    expect(response.body).not_to include('Gracias por su preferencia') # el pie está apagado

    skip 'sin wkhtmltopdf' unless Quotes::Pdf.available?
    get "/cotizacion/#{quote.public_token}/pdf"
    expect(response.media_type).to eq('application/pdf')
    expect(response.body).to start_with('%PDF')
  end

  it 'al mandar la cotización adjunta su PDF' do
    quote = quote_with_items
    inbox = create(:inbox, account: account)
    create(:conversation, account: account, inbox: inbox, contact: contact)
    blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new('%PDF-1.4'), filename: 'COT.pdf', content_type: 'application/pdf')
    allow(Quotes::Pdf).to receive(:available?).and_return(true)
    allow(Quotes::Pdf).to receive(:new).and_return(instance_double(Quotes::Pdf, blob: blob))
    message = Quotes::Delivery.new(quote, admin).deliver!
    expect(message.attachments.first.file.filename.to_s).to eq('COT.pdf')
  end
end
