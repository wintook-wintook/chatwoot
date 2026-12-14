# frozen_string_literal: true

# «Campaña» (Motor2::Skills::Campaign) — las ligas: cuándo la pide, cuál se le manda y que salga exacta.
module Motor2::Skills::CampaignLinks
  STR = Motor2::Tools::STR

  private

  # Pide «la liga» o no puede entrar: mandar_liga con la que corresponde (la dirección exacta la pone el código).
  LINK_WORDS = /\b(?:liga|link|enlace|url|acceso|no\s+me\s+lleg[oó]|
                no\s+(?:me\s+)?(?:abre|carga|funciona|deja|puedo\s+(?:entrar|abrir|registrar\w*|inscribir\w*)))\b/xi

  def link_note
    return nil unless Array(function.links).any? && @turn.last_customer.to_s.match?(LINK_WORDS)

    'Pide una liga o no puede entrar: usa mandar_liga con la que corresponde (no busques en tus fuentes ni mandes la ' \
      'información completa otra vez).'
  end

  # «Ya pagué», «ya me registré» sin la palabra clave: también lo logró (le preguntaba «¿qué servicio pagaste?»).
  DID_IT = /\bya\s+(?:lo\s+|la\s+|me\s+)?(?:pagu[eé]|compr[eé]|registr[eé]|inscrib[ií]|hice|qued[eé]|est[aá]\s+(?:pagad|comprad|hech))/i
  DID_IT_NOTE = 'Dice que YA lo hizo: usa ya_lo_hizo y escribe la respuesta que te da. No le pidas comprobantes ni que te diga qué hizo.'

  def did_it?
    text = @turn.last_customer.to_s
    %w[external done].include?(function.goal) && text.match?(DID_IT) && !text.match?(/\?|\bpero\b|\berror\b|\bno\b/i)
  end

  # Compra en línea: «lo quiero», «¿cómo pago?» → la liga va siempre (a veces le preguntaba otra cosa).
  def with_purchase_link(reply)
    link = purchase_link
    return reply if link.nil? || reply.blank? || reply.include?(link['url'])

    said = reply.sub(/\s*¿[^¿?]*\?[^¿?]{0,120}\z/, '').strip
    "#{said.presence || '¡Con gusto!'} Aquí tienes la liga de #{link['name'].downcase}: #{link['url']}"
  end

  def purchase_link
    return unless function.goal == 'external' && wants_it? && @turn.decision.nil?

    Array(function.links).find { |l| l['use'] == 'package' }
  end

  def link_tools
    links = Array(function.links)
    return [] if links.empty?

    uses = links.map { |l| "«#{l['name']}»: #{Motor2::Functions::CampaignSeller::LINK_USE[l['use']]}" }.join('; ')
    [fn('mandar_liga', "Pide una liga o tiene un problema para entrar: se le manda la que corresponde, exacta. #{uses}.",
        { liga: { type: 'string', enum: links.pluck('name') } }, %w[liga])]
  end

  ALREADY_DONE = 'Ya lo hizo: no necesita la liga. Contesta solo la respuesta de ya_lo_hizo.'

  def send_link(name)
    return { error: Motor2::CampaignIntent::NO_LINK_ASKED } unless @turn.link_fits?
    return { error: ALREADY_DONE } if keyword_said? && !@turn.last_customer.to_s.match?(LINK_WORDS)

    link = Array(function.links).find { |l| l['name'] == name.to_s } || Array(function.links).first
    trace.event(:liga, link['name'])
    @link_url = link['url']
    attach_rule('interest') # pedir la liga ya es interés: sus imágenes van con ella (una vez)
    { ok: true, nota: "Listo. Escribe en una frase «Aquí tienes la liga de #{link['name'].downcase}:» y la liga EXACTA, sin cambiarla: " \
                      "#{link['url']}. Nada más (no ofrezcas la información completa)." }
  end

  # La que mandó y no puso en su mensaje. Si ya lo hizo («REGISTRADO»), sobra.
  def link_missing?(reply) = @link_url.present? && reply.present? && reply.exclude?(@link_url) && @turn.decision&.first != 'achieved'

  # Las ligas que van «con la información» (registro, compra, pago) salen al final aunque no estén en el texto;
  # si ya la escribieron en él, no se repite. En todos los tipos.
  def with_package_links(text)
    missing = Array(function.links).select { |l| l['use'] == 'package' && l['url'].present? && text.exclude?(l['url']) }
    missing.reduce(text.rstrip) { |all, l| "#{all}\n\n#{l['name']}: #{l['url']}" }
  end
end
