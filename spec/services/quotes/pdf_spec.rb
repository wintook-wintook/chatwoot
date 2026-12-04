# frozen_string_literal: true

require 'rails_helper'

# Hojas del PDF (settings.pages): encabezado y pie por hoja con wkhtmltopdf parchado.
RSpec.describe Quotes::Pdf do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:quote) { Quotes::SampleQuote.example(account, user) }

  def format_with(pages)
    account.quote_formats.new(name: 'Hojas', settings: { pages: pages, footer: { text: 'Gracias por su preferencia' } })
  end

  def command_for(format, dir)
    pdf = described_class.new(quote, format: format)
    [pdf, pdf.send(:command, dir)]
  end

  it 'limpia las opciones: solo modos y campos conocidos; lo que no venga queda de fábrica' do
    format = format_with(header: 'reduced', footer: 'nope', page_numbers: 'false', reduced_fields: %w[logo hack], header_height: 99)
    format.valid?
    expect(format.settings['pages']).to eq('header' => 'reduced', 'page_numbers' => false, 'reduced_fields' => ['logo'])
    expect(format.config['pages']).to include('footer' => 'end', 'repeat_table_header' => true, 'header_height' => 'auto')
  end

  it 'sin wkhtmltopdf parchado el documento sale como siempre (encabezado y pie en su lugar, sin regiones)' do
    doc = Quotes::Document.new(quote, format: format_with(header: 'all', footer: 'all'))
    expect(doc.blocks).to include('header', 'footer')
    expect([doc.header_region?, doc.footer_region?, doc.margin_top_mm, doc.margin_bottom_mm]).to eq([false, false, 14, 16])
  end

  it 'por hojas: el encabezado y el pie salen del cuerpo y van arriba y abajo de cada hoja, con su espacio' do
    allow(described_class).to receive(:paged?).and_return(true)
    Dir.mktmpdir do |dir|
      pdf, command = command_for(format_with(header: 'all', footer: 'all'), dir)
      expect(pdf.document.blocks).not_to include('header', 'footer')
      expect(command).to include('--header-html', "#{dir}/header.html", '--footer-html', "#{dir}/footer.html")
      expect(command[command.index('--margin-top') + 1].to_i).to be > 14
      footer = File.read("#{dir}/footer.html")
      expect(footer).to include('Gracias por su preferencia', 'data-when="always"', 'class="q-page-number"')
    end
  end

  it 'reducido de la 2ª hoja en adelante y pie solo en la última; el pie de página con variables' do
    allow(described_class).to receive(:paged?).and_return(true)
    Dir.mktmpdir do |dir|
      pdf, = command_for(format_with(header: 'reduced', footer: 'last', reduced_fields: %w[client folio]), dir)
      expect(pdf.document.blocks).to include('header')
      expect(File.read("#{dir}/header.html")).to include('data-when="after_first"', 'Cliente de ejemplo', 'COT-0001')
      expect(File.read("#{dir}/footer.html")).to include('data-when="last"', 'Gracias por su preferencia')

      pdf, = command_for(format_with(footer: 'page_and_end', page_footer_text: 'Para {{cliente}}', page_numbers: false), dir)
      expect(pdf.document.blocks).to include('footer')
      footer = File.read("#{dir}/footer.html")
      expect(footer).to include('Para Cliente de ejemplo')
      expect(footer).not_to include('class="q-page-number"')
    end
  end

  it 'solo en la primera, al final y sin número de hoja: sin regiones, como siempre' do
    allow(described_class).to receive(:paged?).and_return(true)
    Dir.mktmpdir do |dir|
      _, command = command_for(format_with(header: 'first', footer: 'end', page_numbers: false), dir)
      expect(command).not_to include('--header-html', '--footer-html')
    end
  end

  it 'títulos de la tabla: se repiten salvo que el formato diga que no' do
    allow(described_class).to receive(:paged?).and_return(true)
    html = described_class.new(quote, format: format_with(repeat_table_header: false)).html
    expect(html).to include('.qdoc .q-items thead { display: table-row-group; }')
    expect(described_class.new(quote, format: format_with({})).html).not_to include('table-row-group')
  end

  describe 'firmas' do
    def signatures_html(align, seller: true, client: true)
      format = account.quote_formats.new(name: 'Firmas', settings: {
                                           blocks: [{ key: 'signatures', on: true, align: align }],
                                           signatures: { seller: seller, client: client }
                                         })
      ApplicationController.render(partial: 'quotes/signatures', locals: { doc: Quotes::Document.new(quote, format: format) })
    end

    def widths(html) = html.scan(/<td style="width: ([\d.]+)%/).flatten.map(&:to_f)

    it 'a los lados como siempre (45 · 10 · 45) o juntas a la izquierda, al centro o a la derecha' do
      expect(widths(signatures_html('spread'))).to eq([45, 10, 45])
      expect(widths(signatures_html('left'))).to eq([40, 6, 40, 14])
      expect(widths(signatures_html('center'))).to eq([7, 40, 6, 40, 7])
      expect(widths(signatures_html('right'))).to eq([14, 40, 6, 40])
      expect(widths(signatures_html('center', seller: false))).to eq([27.5, 45, 27.5])
      expect(widths(signatures_html('right', seller: false))).to eq([55, 45])
    end

    it 'la alineación de cada bloque solo acepta sus opciones (justificado no es de firmas, a los lados no es de textos)' do
      format = account.quote_formats.new(name: 'x', settings: { blocks: [{ key: 'signatures', on: true, align: 'justify' },
                                                                         { key: 'terms', on: true, align: 'spread' }] })
      format.valid?
      expect(format.block_align('signatures')).to eq('spread')
      expect(format.block_align('terms')).to eq('left')
    end

    it 'al pie de la última o de cada hoja: salen del cuerpo, van abajo y apartan su espacio' do
      allow(described_class).to receive(:paged?).and_return(true)
      Dir.mktmpdir do |dir|
        { 'last' => 'last', 'all' => 'always' }.each do |mode, rule|
          pdf, command = command_for(format_with(signatures: mode, page_numbers: false), dir)
          expect(pdf.document.blocks).not_to include('signatures')
          expect(File.read("#{dir}/footer.html")).to include("data-when=\"#{rule}\"", 'q-sign')
          expect(command[command.index('--margin-bottom') + 1].to_i).to be >= 24
        end
        pdf, command = command_for(format_with(signatures: 'in_place', page_numbers: false), dir)
        expect(pdf.document.blocks).to include('signatures')
        expect(command).not_to include('--footer-html')
      end
    end
  end
end
