# frozen_string_literal: true

# Correo de un toque de campaña: el bloque «Botón» del editor (EmailEditor.vue) sale como `[texto](liga)` en su propio
# párrafo y el markdown lo deja en liga subrayada. Aquí cada párrafo que es solo una liga se vuelve un botón como el de
# «Así le llega» (EmailPreview.vue). Va en tabla con fondo de color y estilos en línea: así lo pinta también Outlook de
# escritorio, que ignora el padding y el border-radius de un <a>. Las ligas dentro de un texto se quedan como ligas.
class TrackingCampaigns::EmailButtons
  COLOR = '#369eff' # woot-500, el de la vista previa
  TEXT_COLOR = '#ffffff'

  def self.render(html) = new(html).render

  def initialize(html)
    @html = html.to_s
  end

  def render
    fragment = Nokogiri::HTML::DocumentFragment.parse(@html)
    fragment.css('p').each { |paragraph| replace_with_button(paragraph) }
    # rubocop:disable Rails/OutputSafety
    fragment.to_html.html_safe
    # rubocop:enable Rails/OutputSafety
  end

  private

  def replace_with_button(paragraph)
    link = lone_link(paragraph)
    return unless link

    paragraph.replace(button_html(link['href'], link.text.strip))
  end

  # Los botones de Generar citas (TrackingCampaigns::EmailChoices): «Tengo dudas» con borde y «No me interesa» como
  # liga discreta en gris, para que no le quiten la atención a «Agendar mi cita».
  SECONDARY = %r{/respuesta/dudas/}
  QUIET = %r{/respuesta/no/}

  def quiet_html(href, text)
    '<p style="margin: 8px 0; font-family: Arial, Helvetica, sans-serif; font-size: 13px;">' \
      "<a href=\"#{CGI.escapeHTML(href)}\" target=\"_blank\" style=\"color: #64748b; text-decoration: underline;\">#{CGI.escapeHTML(text)}</a></p>"
  end

  def secondary_html(href, text)
    link_style = 'display: inline-block; padding: 9px 19px; font-family: Arial, Helvetica, sans-serif; font-size: 15px; ' \
                 "font-weight: bold; line-height: 20px; color: #{COLOR}; text-decoration: none; " \
                 "background-color: #{TEXT_COLOR}; border: 1px solid #{COLOR}; border-radius: 6px;"
    <<~HTML
      <table role="presentation" cellspacing="0" cellpadding="0" border="0" style="margin: 12px 0;">
        <tr>
          <td align="center" bgcolor="#{TEXT_COLOR}" style="border-radius: 6px; background-color: #{TEXT_COLOR};">
            <a href="#{CGI.escapeHTML(href)}" target="_blank" style="#{link_style}">#{CGI.escapeHTML(text)}</a>
          </td>
        </tr>
      </table>
    HTML
  end

  # El párrafo trae una sola liga, sin más texto alrededor, y la liga tiene texto propio (no una imagen).
  def lone_link(paragraph)
    elements = paragraph.element_children
    return unless elements.size == 1 && elements.first.name == 'a'

    link = elements.first
    return if link['href'].blank? || link.text.strip.blank? || link.at_css('img')
    return unless paragraph.text.strip == link.text.strip

    link
  end

  def button_html(href, text)
    return quiet_html(href, text) if href.to_s.match?(QUIET)
    return secondary_html(href, text) if href.to_s.match?(SECONDARY)

    link_style = 'display: inline-block; padding: 10px 20px; font-family: Arial, Helvetica, sans-serif; font-size: 15px; ' \
                 "font-weight: bold; line-height: 20px; color: #{TEXT_COLOR}; text-decoration: none; " \
                 "background-color: #{COLOR}; border-radius: 6px;"
    <<~HTML
      <table role="presentation" cellspacing="0" cellpadding="0" border="0" style="margin: 12px 0;">
        <tr>
          <td align="center" bgcolor="#{COLOR}" style="border-radius: 6px; background-color: #{COLOR};">
            <a href="#{CGI.escapeHTML(href)}" target="_blank" style="#{link_style}">#{CGI.escapeHTML(text)}</a>
          </td>
        </tr>
      </table>
    HTML
  end
end
