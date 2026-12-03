# Cotizaciones › Formatos — el PDF de la cotización con su formato, con wkhtmltopdf (las imágenes van dentro del
# HTML). Se descarga desde la liga del cliente, se adjunta al mandar la cotización (Quotes::Delivery) y se ve desde
# el diseñador («Ver PDF»).
#
#   Quotes::Pdf.available?          → si el servidor tiene wkhtmltopdf
#   Quotes::Pdf.paged?              → si es el de Qt parchado: encabezado y pie por hoja, número de hoja y títulos de
#                                     la tabla en cada hoja (settings.pages, Quotes::DocumentPages). El de Ubuntu no lo
#                                     soporta: ahí el PDF sale continuo, como siempre.
#   Quotes::Pdf.new(quote).render   → los bytes del PDF (lanza Quotes::Pdf::Error si falla)
#   Quotes::Pdf.new(quote).blob     → ActiveStorage::Blob listo para adjuntar a un mensaje
#
# WKHTMLTOPDF_PATH escoge el binario (p. ej. /opt/wkhtmltox-0.12.6.1/bin/wkhtmltopdf, el parchado).
class Quotes::Pdf
  Error = Class.new(StandardError)
  BINARY = ENV.fetch('WKHTMLTOPDF_PATH', '/usr/bin/wkhtmltopdf')
  TIMEOUT = 40

  def self.available? = File.executable?(BINARY)

  def self.paged?
    return @paged if defined?(@paged)

    @paged = available? && Open3.capture2e(BINARY, '--version').first.include?('patched qt')
  rescue StandardError
    @paged = false
  end

  def initialize(quote, format: nil)
    @quote = quote
    @format = format
  end

  def filename = "#{@quote.folio}.pdf"

  def render
    raise Error, 'wkhtmltopdf no está instalado' unless self.class.available?

    Dir.mktmpdir('cotizacion-pdf') do |dir|
      out, err, status = Timeout.timeout(TIMEOUT) { Open3.capture3(*command(dir), stdin_data: html, binmode: true) }
      raise Error, "wkhtmltopdf: #{err.to_s.lines.last(3).join.strip}" unless status.success? && out.start_with?('%PDF')

      out
    end
  rescue Timeout::Error
    raise Error, 'wkhtmltopdf tardó demasiado'
  end

  def blob
    ActiveStorage::Blob.create_and_upload!(io: StringIO.new(render), filename: filename, content_type: 'application/pdf')
  end

  def html = render_template('quotes/standalone', pdf: true)

  def document
    @document ||= Quotes::Document.new(@quote, format: @format, inline_images: true, paged: self.class.paged?)
  end

  private

  def render_template(template, **locals)
    I18n.with_locale(@quote.account.locale.presence || I18n.default_locale) do
      ApplicationController.render(template: template, layout: false, locals: { doc: document, **locals })
    end
  end

  def command(dir)
    doc = document
    [BINARY, '--quiet', '--encoding', 'utf-8', '--page-size', doc.brand['paper'] == 'a4' ? 'A4' : 'Letter',
     '--margin-top', "#{doc.margin_top_mm}mm", '--margin-bottom', "#{doc.margin_bottom_mm}mm",
     '--margin-left', '14mm', '--margin-right', '14mm', *region(dir, :header), *region(dir, :footer),
     '--print-media-type', '-', '-']
  end

  # El encabezado o el pie de cada hoja, en su archivo (wkhtmltopdf lo abre una vez por hoja).
  def region(dir, side)
    return [] unless side == :header ? document.header_region? : document.footer_region?

    path = File.join(dir, "#{side}.html")
    File.write(path, render_template('quotes/page_region', region: side))
    ["--#{side}-html", path, "--#{side}-spacing", side == :header ? '4' : '3']
  end
end
