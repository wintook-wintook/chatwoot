# frozen_string_literal: true

# ================================================================================
# prospeccion V4 — LISTA DE NO CONTACTAR (BAJA)
# ================================================================================
# Plan: docs/prospeccion_estudio.md (§9 F3, §10 V4, D11).
#
#   Cómo llega:  'link'  → el enlace del correo (/baja/:token) o la baja con un clic de Gmail
#                'reply' → respondió «no me escriban», «dame de baja», «baja», «stop»…
#                'agent' → la marcó alguien a mano
#   Qué hace:    contacts.opted_out_at / opted_out_source; cancela sus seguimientos activos.
#                Es por contacto y vale en todos los canales: ninguna campaña lo vuelve a
#                inscribir (TrackingCampaigns::Enroll → 'opted_out').
#   El enlace va firmado (token corto con HMAC, propósito opt_out): no se puede adivinar ni alterar.
# ================================================================================
#   Etiqueta:    al contacto le queda «baja» (se ve en el contacto y en sus conversaciones); al quitar la baja, se quita.
module ContactTrackings::OptOut
  SOURCES = %w[link reply agent].freeze
  LABEL = 'baja'
  ACTIVE_STATUSES = %w[pending scheduled active paused].freeze

  # Frases que piden no volver a ser contactado. «No me interesa» NO es baja: es una salida
  # del prospecto (V5), se le puede volver a buscar más adelante.
  # Solo formas de PETICIÓN («no me escriban», «no me vuelvan a contactar»): «no me escribieron
  # los precios» no es una baja.
  ASK = '(?:escrib(?:an|as|a)|contact(?:en|es|e)|env[ií](?:en|es|e)|mand(?:en|es|e))'
  INFINITIVE = '(?:escribir|contactar|enviar|mandar)'
  REQUEST = /
    \b(?:
      d[aeé]n?me\s+de\s+baja | darme\s+de\s+baja | dar\s+de\s+baja |
      (?:ya\s+)?no\s+(?:me\s+)?#{ASK}\b |
      no\s+(?:me\s+)?vuelv(?:an|as|a)\s+a\s+#{INFINITIVE}\b |
      no\s+quiero\s+(?:recibir|que\s+me\s+#{ASK}) |
      qu[ií]t[ae]n?me\s+de\s+(?:su|tu|la|esta|sus)\s+lista |
      (?:borr|elimin)\w*\s+mis\s+datos |
      unsubscribe
    )
  /xi
  ONLY_WORD = /\A\s*(?:baja|stop|alto|unsubscribe)\s*[.!¡]*\s*\z/i

  module_function

  def call(contact, source:)
    return false if contact.nil? || contact.opted_out?

    contact.update_columns(opted_out_at: Time.current, opted_out_source: source.to_s, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    active = contact.contact_trackings.where(status: ACTIVE_STATUSES)
    active.update_all(prospect_exit: 'opted_out') # rubocop:disable Rails/SkipsModelValidations -- prospeccion V5
    active.find_each(&:cancel!)
    TrackingCampaigns::ContactLabels.apply(contact, add: LABEL, kind: 'opt_out')
    Rails.logger.info "[OptOut] Contacto ##{contact.id} pidió no ser contactado (#{source})"
    true
  end

  def undo(contact)
    contact.update_columns(opted_out_at: nil, opted_out_source: nil, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    contact.update!(label_list: contact.label_list - [LABEL]) if contact.label_list.include?(LABEL)
  end

  def requested_in?(text)
    text = text.to_s
    text.match?(ONLY_WORD) || text.match?(REQUEST)
  end

  # Solo la baja dicha con esas palabras («baja», «stop», «darme de baja»). La usa una Campaña con IA que tiene su
  # propia etiqueta «no…»: «no me inviten», «no me manden nada» los decide su agente (solo de ese tipo de campaña).
  HARD = /\b(?:d[aeé]n?me|darme|dar)\s+de\s+baja\b/i
  # También es baja de todo (no solo de ese tipo de campaña) pedir que no le escriban NADA: «no me manden nada», «ya no
  # me escriban», «no quiero recibir más mensajes», «quítenme de su lista», «borren mis datos». «No me manden
  # invitaciones» o «no me escriban de eventos» llevan un «de qué»: esas las decide el agente (etiqueta «no…» del tipo).
  NOTHING = /
    (?:\A|[.!¡,;]\s*)(?:por\s+favor\s+|ya\s+)*no\s+(?:me\s+)?(?:vuelv(?:an|as|a)\s+a\s+#{INFINITIVE}|#{ASK})
      (?:\s+(?:nada|m[aá]s|ya|nunca|por\s+favor|gracias))*\s*[.!]*\s*\z |
    \bno\s+(?:me\s+)?(?:#{ASK}|vuelv(?:an|as|a)\s+a\s+#{INFINITIVE})\s+(?:nada|ning[uú]n\s+mensaje|m[aá]s\s+mensajes)\b |
    \bno\s+quiero\s+recibir\s+(?:m[aá]s\s+)?(?:mensajes|nada|informaci[oó]n|publicidad|promociones\s+ni\s+nada)\b |
    \bqu[ií]t[ae]n?me\s+de\s+(?:su|tu|la|esta|sus)\s+lista |
    \b(?:borr|elimin)\w*\s+mis\s+datos |
    \b(?:ya\s+)?dej(?:a|e|en)\s+de\s+(?:molestar|fastidiar|chingar|estar\s+molestando|escribir)(?:me|nos)?\s*(?:[.!,;]|\z) |
    \bunsubscribe\b
  /xi

  def hard_requested_in?(text)
    text = text.to_s
    text.match?(ONLY_WORD) || text.match?(HARD) || text.match?(NOTHING)
  end

  # Cualquier forma de decir que no quiere estos mensajes. «¿Cuándo me entregan mi pedido?» no lo es, aunque el modelo lo
  # tome como baja (caso real, 2026-12-14).
  REFUSAL = /
    \bno\s+(?:me\s+|nos\s+)?(?:interes|invit|molest|llam|recuerd|insist)\w* |
    \bno\s+quiero\b | \bdej(?:a|e|en)\s+de\b | \bspam\b | \bqu[ií]t(?:ar|en|a|e)\w*\s+de\b | \bno\s+gracias\b | \bhart[oa]s?\b |
    \bya\s+no\b[^.?!]*\b(?:mensajes?|avisos?|promoci\w*|invit\w*|encuestas?|recordatorios?|correos?)\b
  /xi

  def refusal?(text) = requested_in?(text) || hard_requested_in?(text) || text.to_s.match?(REFUSAL)

  # Dice de qué: «ya no me manden avisos», «no me inviten a eventos».
  ONLY_THIS = /\b(?:avisos?|promoci[oó]n(?:es)?|ofertas?|invit\w*|eventos?|encuestas?|recordatorios?|de\s+esto|para\s+esto|
                 est[oea]s?\s+(?:mensajes?|informaci[oó]n))\b/xi

  # Campaña con IA: ¿la baja es de todo o solo de ese tipo? «BAJA» y «no me manden nada» son de todo; con un «de qué», solo
  # de ese tipo aunque el modelo la marque de todo (caso real, 2026-12-14).
  def everything?(text, model_says)
    hard_requested_in?(text) || (model_says && !text.to_s.match?(ONLY_THIS))
  end

  # Token corto «<id del contacto>-<firma de 12>» (HMAC con secret_key_base, propósito opt_out): no se puede adivinar ni
  # alterar. contact_for acepta también el signed_id largo de los correos que salieron antes.
  SHORT_TOKEN = /\A(\d+)-(\h{12})\z/

  def token(contact) = "#{contact.id}-#{token_digest(contact.id)}"

  def contact_for(token)
    match = SHORT_TOKEN.match(token.to_s)
    return Contact.find_signed(token.to_s, purpose: :opt_out) unless match
    return unless ActiveSupport::SecurityUtils.secure_compare(match[2], token_digest(match[1]))

    Contact.find_by(id: match[1])
  end

  def token_digest(id) = OpenSSL::HMAC.hexdigest('SHA256', Rails.application.secret_key_base, "opt_out:#{id}").first(12)

  def url(contact)
    host = ENV.fetch('FRONTEND_URL', '').chomp('/')
    "#{host}/baja/#{token(contact)}"
  end

  # El enlace de baja para los correos que escribe un Agente IA en esa conversación (nil si no aplica).
  def url_for_conversation(conversation)
    return unless conversation&.inbox&.email? && conversation.contact
    return unless ContactTracking.exists?(conversation_id: conversation.id)

    url(conversation.contact)
  end
end
