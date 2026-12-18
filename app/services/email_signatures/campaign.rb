# frozen_string_literal: true

# Firmas de correo — la de una campaña (brief['signature_id']): el id de una del catálogo, 'none' (sin firma) o nada (la
# campaña es de antes: sigue con su firma de texto, ContactTrackings::Signature). Si se edita la firma, los correos que
# faltan por salir ya llevan la nueva.
module EmailSignatures::Campaign
  NONE = 'none'

  module_function

  # Lo que se guarda: 'none', el id o nil.
  def clean(value)
    text = value.to_s
    return NONE if text == NONE

    text.to_i if text.match?(/\A\d+\z/)
  end

  # ¿Ya eligió en el catálogo? Entonces la de texto no va.
  def chosen?(campaign) = campaign.present? && campaign.motor2? && campaign.brief.to_h['signature_id'].present?

  # Para escogerla en la campaña, con su diseño.
  def options(account)
    account.email_signatures.ordered.map { |s| s.slice(:id, :name, :principal).merge(html: EmailSignatures::Html.new(s).render) }
  end

  def for(campaign)
    return unless chosen?(campaign) && campaign.brief['signature_id'] != NONE

    campaign.account.email_signatures.find_by(id: campaign.brief['signature_id'])
  end

  # El HTML del correo con la firma, antes del «Darse de baja» (o al final).
  def place(html, signature, banner: true)
    block = signature ? EmailSignatures::Html.new(signature, banner: banner).render : ''
    return html if block.blank?

    fragment = Nokogiri::HTML::DocumentFragment.parse(html.to_s)
    footer = fragment.css('a[href*="/baja/"]').last&.ancestors('p')&.first
    footer ? footer.add_previous_sibling(block.to_str) : fragment.add_child(Nokogiri::HTML::DocumentFragment.parse(block.to_str))
    fragment.to_html.html_safe # rubocop:disable Rails/OutputSafety
  end

  # Al borrar una firma en uso: sus campañas pasan a otra (id) o a ninguna.
  def replace!(signature, other)
    signature.campaigns.find_each { |campaign| campaign.update!(brief: campaign.brief.merge('signature_id' => other&.id || NONE)) }
  end
end
