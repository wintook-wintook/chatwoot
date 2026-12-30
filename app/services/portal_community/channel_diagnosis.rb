# Mejoras del agente de soporte · F7 (docs/mejoras_agente_soporte_plan.md): «mi canal no funciona». Antes de revisar hay
# que saber cuál y qué le pasa; lo que falte se pregunta con botones, un dato a la vez:
#   1. ¿Cuál? Con muchas bandejas, primero el tipo (WhatsApp, Correo…) y luego la bandeja. Si solo hay una, es esa.
#   2. ¿Qué le pasa? (SYMPTOMS)
#   3. Con las dos cosas, qué revisiones de soporte tocan (Assistant::SupportTools#support_check).
#   step(canal:, sintoma:) → { ask:, choices: } | { error: } | { inbox:, checks:, sintoma: }
# Solo las bandejas que la persona ve.
class PortalCommunity::ChannelDiagnosis
  MAX_BUTTONS = 8
  # clave → [botón, revisiones]
  SYMPTOMS = {
    'no_recibe' => ['No me llegan mensajes', %w[channel system]],
    'no_envia' => ['No salen mis mensajes', %w[channel message system]],
    'ia_no_contesta' => ['El agente IA no contesta', %w[ai_agent channel]],
    'error_conexion' => ['Marca error o pide reconectar', %w[channel screen]],
    'todo' => ['No sé, revísalo todo', %w[channel message ai_agent system]]
  }.freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @checks = Support::Checks::Channels.new(account: account, user: user, grant: grant, zone: zone)
  end

  # Solo cuál (para probarlo): { inbox: } | { ask:, choices: } | { error: }
  def pick(canal)
    @asking = 'quieres probar'
    found = candidates(canal.to_s.squish)
    return { error: "No hay ninguna bandeja «#{canal}» entre las que ve. Tiene: #{names(inboxes).presence || 'ninguna'}." } if found.empty?

    found.many? ? ask_which(found) : { inbox: found.first }
  end

  # Dali quiso preguntar cuál es: los de verdad, del tipo que nombra la pregunta. { inbox: } | { ask:, choices: } | { error: }
  def which(question)
    @asking = 'quieres ver'
    word = channel_word(question)
    found = word ? inboxes.select { |inbox| kind(inbox).start_with?(word) } : inboxes
    return { error: "No tiene canales de ese tipo entre los que ve. Tiene: #{names(inboxes).presence || 'ninguno'}." } if found.empty?

    found.many? ? ask_which(found) : { inbox: found.first }
  end

  # Una bandeja suya, o un tipo de canal.
  def any_like?(name) = channel_word(name).present? || candidates(name).any?

  def step(canal: nil, sintoma: nil)
    return { error: 'No tiene bandejas a la vista: no es colaborador de ninguna. Que lo pida a su Administrador.' } if inboxes.empty?

    found = candidates(canal.to_s.squish)
    return { error: "No hay ninguna bandeja «#{canal}» entre las que ve. Tiene: #{names(inboxes)}." } if found.empty?
    return ask_which(found) if found.many?
    return ask_symptom(found.first) unless SYMPTOMS.key?(sintoma.to_s)

    { inbox: found.first, sintoma: SYMPTOMS[sintoma.to_s].first, checks: SYMPTOMS[sintoma.to_s].last }
  end

  private

  # «Interno» es el chat del equipo, no un canal de clientes.
  def inboxes
    @inboxes ||= @checks.send(:inboxes).where.not(channel_type: 'Channel::Internal').includes(:channel).to_a
  end

  def kind(inbox) = @checks.send(:type_name, inbox)
  def names(list) = list.first(MAX_BUTTONS).map { |inbox| "«#{inbox.name}»" }.join(', ')

  # «online» no es LINE.
  def channel_word(text)
    text = text.to_s.downcase
    Assistant::SupportHints::SUPPORT_CHANNEL_WORDS.find { |word, _| text.match?(/(?<![[:alpha:]])(?:#{word.source})(?![[:alpha:]])/) }&.last
  end

  # Nombre exacto, el tipo de canal («WhatsApp») o parte del nombre.
  def candidates(value)
    return inboxes if value.blank?

    text = value.downcase.delete('«»')
    exact = inboxes.select { |inbox| [inbox.id.to_s, inbox.name.squish.downcase].include?(text) }
    exact.presence || of_kind(text).presence || inboxes.select { |inbox| inbox.name.downcase.include?(text) }
  end

  def of_kind(text)
    word = Assistant::SupportHints::SUPPORT_CHANNEL_WORDS.find { |pattern, _| text.match?(/\A(?:#{pattern.source})\z/) }&.last
    inboxes.select { |inbox| kind(inbox).downcase == text || (word && kind(inbox).start_with?(word)) }
  end

  def ask_which(found)
    kinds = found.map { |inbox| kind(inbox) }.uniq
    return { ask: "¿Qué tipo de canal es el que #{@asking || 'no te funciona'}?", choices: kinds } if found.size > MAX_BUTTONS && kinds.many?

    ask_name(found, found.first(MAX_BUTTONS))
  end

  def ask_name(found, shown)
    same = shown.select { |inbox| found.count { |other| other.name == inbox.name } > 1 }
    more = " Son #{found.size}; si no está en los botones, escríbeme su nombre." if found.size > MAX_BUTTONS
    { ask: "¿Cuál de tus canales #{@asking || 'no funciona'}?#{more}#{same_name_note(same)}",
      choices: shown.map { |inbox| same.include?(inbox) ? inbox.id.to_s : inbox.name } }
  end

  # Dos bandejas con el mismo nombre no se distinguen por el botón: llevan su número.
  def same_name_note(same)
    return if same.empty?

    "\n\nHay varios con el mismo nombre:\n#{same.map { |inbox| "- #{inbox.id}: #{inbox.name} (#{kind(inbox)})" }.join("\n")}"
  end

  def ask_symptom(inbox)
    { ask: "¿Qué está pasando con «#{inbox.name}» (#{kind(inbox)})?", choices: SYMPTOMS.values.map(&:first) }
  end
end
