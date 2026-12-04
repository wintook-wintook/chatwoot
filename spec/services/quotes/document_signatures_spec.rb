# frozen_string_literal: true

require 'rails_helper'

# Lo que dice cada firma bajo la línea (settings.signatures) y los bloques Encabezado/Pie apagados en el PDF por hojas.
RSpec.describe Quotes::DocumentSignatures do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, name: 'Laura Molina') }
  let(:quote) do
    Quotes::SampleQuote.example(account, user).tap do |q|
      q.organization = account.organizations.new(name: 'Transportes ACME', tax_id: 'TAC010101AB1')
    end
  end

  before do
    CaseSetting.for_account(account).update!(company_profile: { 'legal_name' => 'GM Transport SA' })
    account.account_users.find_by(user: user).update!(phone: '5512345678')
  end

  def doc(signatures = {}, blocks: nil, pages: nil, paged: false)
    settings = { signatures: { seller: true, client: true }.merge(signatures), footer: { text: 'Gracias por su preferencia' } }
    settings[:blocks] = blocks if blocks
    settings[:pages] = pages if pages
    format = account.quote_formats.new(name: 'Firmas', settings: settings)
    format.valid?
    Quotes::Document.new(quote, format: format, paged: paged)
  end

  def html(document) = ApplicationController.render(partial: 'quotes/signatures', locals: { doc: document })

  it 'por omisión, como siempre: el vendedor con su nombre y la empresa; el cliente con «Firma de aceptación»' do
    document = doc
    expect(document.seller_signature_lines).to eq([['Laura Molina', true], ['GM Transport SA', false]])
    expect(document.client_signature_lines).to eq([[I18n.t('quote_formats.client_signature'), true]])
  end

  it 'el vendedor con celular, correo y texto propio (hasta 3 renglones, con variables)' do
    document = doc({ seller_fields: %w[name phone email], seller_text: "Ejecutiva de ventas\nTel. {{vendedor_telefono}}\nTres\nCuatro" })
    expect(document.seller_signature_lines.map(&:first))
      .to eq(['Laura Molina', '5512345678', user.email, 'Ejecutiva de ventas', 'Tel. 5512345678', 'Tres'])
    expect(html(document)).to include('Laura Molina<br><span class="q-small q-muted">5512345678</span>')
  end

  it 'el cliente: contacto, empresa o ambos, con RFC y texto; si ya aceptó, el nombre con el que firmó y la fecha' do
    expect(doc({ client_name: 'contact' }).client_signature_lines.first).to eq(['Cliente de ejemplo', true])
    expect(doc({ client_name: 'organization' }).client_signature_lines.first).to eq(['Transportes ACME', true])
    both = doc({ client_name: 'both', client_fields: %w[tax_id], client_text: 'Nombre, firma y sello' })
    expect(both.client_signature_lines)
      .to eq([['Cliente de ejemplo', true], ['Transportes ACME', false], ['TAC010101AB1', false], ['Nombre, firma y sello', false]])

    quote.assign_attributes(accepted_by_name: 'Juan Pérez', status: :won, decided_at: Time.zone.local(2026, 12, 1))
    expect(doc({ client_name: 'both', client_fields: %w[tax_id] }).client_signature_lines.map(&:first))
      .to eq(['Juan Pérez', 'TAC010101AB1', I18n.t('quote_formats.accepted_on', date: '01/12/2026')])
  end

  it 'limpia las opciones: solo campos y nombres conocidos; el texto, hasta 3 renglones' do
    format = account.quote_formats.new(name: 'x', settings: { signatures: { seller: true, seller_fields: %w[name hack],
                                                                            client_name: 'nope', seller_text: "a\n\nb\nc\nd" } })
    format.valid?
    expect(format.settings['signatures']).to include('seller_fields' => ['name'], 'seller_text' => "a\nb\nc")
    expect(format.config['signatures']['client_name']).to eq('acceptance')
  end

  it 'al pie de las hojas, el espacio crece con los renglones de la firma' do
    short = doc({}, pages: { signatures: 'all', page_numbers: false }, paged: true)
    long = doc({ seller_fields: %w[name phone email company], seller_text: "Uno\nDos\nTres" },
               pages: { signatures: 'all', page_numbers: false }, paged: true)
    expect(long.margin_bottom_mm - short.margin_bottom_mm).to eq(5 * 5)
  end

  describe 'espacio para firmar' do
    it 'normal como siempre; con tamaño, el mismo alto arriba de las dos líneas' do
      expect(doc.signature_space_mm).to be_nil
      expect(html(doc)).not_to include('mm;')
      spaced = html(doc({ space: 'large' }))
      expect(spaced.scan('<div style="height: 35mm;"></div>').size).to eq(2)
    end

    it 'la firma en línea va dentro del espacio, pegada a la línea' do
      quote.accepted_signature = 'data:image/png;base64,AAAA'
      spaced = html(doc({ space: 'medium' }))
      expect(spaced).to include('<div style="height: 25mm; text-align: center;">', '<div style="height: 10mm;"></div>')
      expect(html(doc)).to include('style="height: 56px;"')
    end

    it 'al pie de las hojas aparta el espacio; solo acepta los tamaños conocidos' do
      pages = { signatures: 'all', page_numbers: false }
      normal = doc({}, pages: pages, paged: true)
      expect(doc({ space: 'xlarge' }, pages: pages, paged: true).margin_bottom_mm - normal.margin_bottom_mm).to eq(50)
      expect(doc({ space: 'enorme' }).config['signatures']['space']).to eq('normal')
    end
  end

  describe 'Encabezado y Pie apagados en el PDF por hojas' do
    let(:all_blocks) { QuoteFormat::BLOCKS.map { |key| { key: key, on: true } } }

    def blocks_without(key) = all_blocks.map { |b| b[:key] == key ? b.merge(on: false) : b }

    it 'el Pie apagado no sale al pie de las hojas ni aparta espacio; el número de hoja sí' do
      on = doc({}, blocks: all_blocks, pages: { footer: 'all', page_numbers: true }, paged: true)
      off = doc({}, blocks: blocks_without('footer'), pages: { footer: 'all', page_numbers: true }, paged: true)
      expect([on.page_footer, off.page_footer]).to eq(%w[all end])
      expect(off.margin_bottom_mm).to be < on.margin_bottom_mm
      region = ApplicationController.render(template: 'quotes/page_region', layout: false, locals: { doc: off, region: :footer })
      expect(region).not_to include('Gracias por su preferencia')
      expect(region).to include('q-page-number')
    end

    it 'el Encabezado apagado no sale en ninguna hoja (ni completo ni reducido)' do
      %w[all reduced].each do |mode|
        document = doc({}, blocks: blocks_without('header'), pages: { header: mode }, paged: true)
        expect([document.page_header, document.header_region?, document.blocks.include?('header')]).to eq(['first', false, false])
      end
    end

    it 'el renglón corto en cada hoja sigue aunque el Pie esté apagado (es una opción aparte)' do
      document = doc({}, blocks: blocks_without('footer'), pages: { footer: 'page_and_end' }, paged: true)
      expect(document.page_footer).to eq('page_and_end')
    end
  end
end
