# frozen_string_literal: true

# «Preguntas y datos del cliente» — lo que el agente debe saber del cliente (carrera, turno,
# presupuesto…). El modelo los guarda con guardar_dato y el código los valida contra los
# valores permitidos (antes, en el 1.0, el modelo escribía «VARIABLES: X=v» en su texto).
# Las marcadas «preguntar» se preguntan una a la vez, en orden.
#
#   skills.data = { 'on' => true, 'fields' => [{ 'key' => 'carrera', 'label' => 'Carrera que le interesa',
#                                                 'ask' => true, 'values' => ['Derecho', 'Psicología'] }] }
# Un dato con 'resets' (p. ej. carrera → ['offer_step']) reinicia esa memoria al cambiar (lección
# 4fe6a065: cambiar de carrera no reiniciaba precio ni beca).
class Motor2::Skills::Data < Motor2::Skills::Base
  CONTACT_FIELDS = %w[nombre correo empresa ciudad].freeze

  def self.key = 'data'

  # También sin campos: guardar nombre y correo del cliente sirve a cualquier agente.
  def on? = true

  # En una campaña los contactos ya son de la empresa: solo se guarda lo que él escribió (Campaña real de prueba, 2026-12-14:
  # la IA tomaba el nombre del saludo, «Hola Mario», y lo escribía encima de «Mario Alberto Duarte»).
  def prepare(history)
    said = Array(history).select { |m| m[:role].to_s == 'user' }.map { |m| m[:content].to_s }
    @customer_said = I18n.transliterate(said.join("\n")).downcase
  end

  def tools
    list = [fn('actualizar_contacto', 'Guarda el nombre, correo, empresa o ciudad que el cliente dijo.',
               { nombre: STR, correo: STR, empresa: STR, ciudad: STR })]
    return list if fields.empty?

    list << fn('guardar_dato', 'Guarda un dato que el cliente dijo (en cuanto lo diga, aunque no lo hayas preguntado).',
               { dato: { type: 'string', enum: fields.pluck('key') }, valor: STR }, %w[dato valor])
  end

  NAME_SAID = /\b(soy|me\s+llamo|mi\s+nombre\s+es|habla)\s+([[:alpha:]]+)/i
  NOT_NAMES = %w[cliente clienta nuevo nueva nuevos del los las una uno muy estudiante esposo esposa mama papa hijo hija
                 doctor doctora licenciado licenciada ingeniero ingeniera parte quien yo].freeze
  NAME_NOTE = '- Si el cliente dice su nombre, correo o empresa («soy Mario»), guárdalo con actualizar_contacto en ese ' \
              'mismo mensaje, aunque no se lo hayas preguntado.'

  # Se presentó («hola, soy Mario»): que lo guarde ya (en real la cita y la cotización salen a su nombre).
  def turn_note
    name = @turn.last_customer.to_s[NAME_SAID, 2]
    return '' if name.blank? || name.length < 3 || NOT_NAMES.include?(name.downcase) ||
                 @turn.conversation&.contact&.name.to_s.downcase.include?(name.downcase)

    "Se presentó como «#{name}»: guárdalo con actualizar_contacto (nombre) en este mensaje."
  end

  def instructions
    return NAME_NOTE if fields.empty?

    lines = fields.map do |f|
      allowed = Array(f['values']).presence
      "  - #{f['key']}: #{f['label']}#{" (uno de: #{allowed.join(', ')})" if allowed}#{' — PREGÚNTALO' if ask?(f)}"
    end
    <<~TEXT.strip
      - DATOS DEL CLIENTE que debes conseguir y guardar con guardar_dato:
      #{lines.join("\n")}
      #{NAME_NOTE}
        En cuanto el cliente diga uno (aunque no se lo hayas preguntado, p. ej. «informes de Derecho»), guárdalo con
        guardar_dato en ese mismo turno y no se lo vuelvas a preguntar. Los marcados «PREGÚNTALO» que falten, pregúntalos
        uno a la vez y en ese orden, sin interrogarlo: entre tus respuestas.
    TEXT
  end

  def memory
    contact = contact_memory
    saved = state.data.slice(*fields.pluck('key'))
    pending = fields.select { |f| ask?(f) && saved[f['key']].blank? }.pluck('key')
    lines = [contact].compact
    lines << "DATOS QUE YA TIENES: #{saved.map { |k, v| "#{k}=#{v}" }.join(', ')}" if saved.any?
    lines << "TE FALTA PREGUNTAR (en orden): #{pending.join(', ')}" if pending.any?
    lines.join("\n")
  end

  def call(name, args)
    name == 'guardar_dato' ? save(args['dato'].to_s, args['valor'].to_s.strip) : update_contact(args)
  end

  private

  # Lo que ya dio (nombre, correo, empresa, ciudad): no se le vuelve a pedir.
  def contact_memory
    known = state.contact.compact_blank
    return if known.empty?

    'DATOS DEL CONTACTO QUE YA TE DIO (no se los vuelvas a pedir; «NO LO TIENE» = no lo tiene o no lo quiso dar): ' \
      "#{known.map { |k, v| "#{k}=#{v}" }.join(', ')}"
  end

  def fields
    @fields ||= Array(setting(:fields)).filter_map do |f|
      f = f.to_h.stringify_keys
      key = f['key'].to_s.parameterize(separator: '_').presence
      key && f.merge('key' => key, 'label' => f['label'].presence || key)
    end
  end

  def ask?(field) = ActiveModel::Type::Boolean.new.cast(field['ask'])

  def save(key, value)
    field = fields.find { |f| f['key'] == key }
    return { error: "No existe el dato «#{key}»." } unless field
    return { error: 'Falta el valor.' } if value.blank?

    value = allowed_value(field, value)
    return { error: "«#{key}» debe ser uno de: #{Array(field['values']).join(', ')}. Si no es ninguno, pregúntale." } if value.nil?

    store(field, value.first(300))
    { ok: true }
  end

  def store(field, value)
    key = field['key']
    changed = state.data[key].present? && state.data[key] != value
    state.data[key] = value
    Array(field['resets']).each { |memory_key| state.values.delete(memory_key.to_s) } if changed
    trace.event(:dato, "#{key}=#{value}")
  end

  # Con valores permitidos, se acepta sin importar mayúsculas ni acentos («derecho» → «Derecho»).
  def allowed_value(field, value)
    allowed = Array(field['values']).map(&:to_s)
    return value if allowed.empty?

    allowed.find { |a| I18n.transliterate(a).casecmp?(I18n.transliterate(value)) }
  end

  # En el chat de prueba solo se anota.
  def update_contact(args)
    data = contact_data(args)
    @turn.noted_contact.merge!(data)
    trace.event(:contacto, data.map { |k, v| "#{k}=#{v}" }.join(', ')) if data.any?
    contact = @turn.conversation&.contact
    write_contact(contact, data) if data.any? && !test? && contact
    { ok: true }
  end

  def contact_data(args)
    data = args.to_h.slice(*CONTACT_FIELDS).transform_values { |v| v.to_s.strip.first(200) }.compact_blank
    data.delete('nombre') if data['nombre'].to_s.match?(NOT_A_NAME)
    data.delete('correo') unless data['correo'].to_s.match?(URI::MailTo::EMAIL_REGEXP)
    campaign? ? data.select { |key, value| said_by_customer?(key, value) } : data
  end

  # «si» a «¿me das tu nombre?» no es su nombre (2026-12-24: el contacto quedaba llamado «si»).
  NOT_A_NAME = /\A\W*(s[ií]|no|ok(ay)?|claro|gracias|hola|bueno|va|sale|cliente)\W*\z/i

  def campaign? = config.function.is_a?(Motor2::Functions::CampaignSeller)

  # Lo escribió él y, si es su nombre, no es un pedazo del que ya tiene.
  def said_by_customer?(key, value)
    value = I18n.transliterate(value).downcase
    return false unless @customer_said.to_s.include?(value)

    key != 'nombre' || I18n.transliterate(@turn.conversation&.contact&.name.to_s).downcase.exclude?(value)
  end

  def write_contact(contact, data)
    attrs = contact.additional_attributes.to_h.merge({ 'city' => data['ciudad'] }.compact) # la empresa se liga como organización
    contact.update(name: data['nombre'] || contact.name, email: data['correo'] || contact.email, additional_attributes: attrs)
    link_company(contact, data['empresa'])
  end

  # Si la empresa que dijo está en Organizaciones (o su correo es de un dominio conocido), se liga (los tres agentes).
  # Si no existe, prospectos y vendedor de campaña la crean como prospecto y lo ligan (el campo «Empresa» del
  # contacto ya no se usa) con una nota para que el equipo la revise; atención a clientes no crea nada.
  def link_company(contact, company)
    return if contact.organization

    org = company.present? ? Motor2::CustomerIdentity.find(config.account, company) : nil
    return contact.update(organization: org) if org
    return if Motor2::CustomerIdentity.by_domain!(contact)

    new_prospect(contact, company) if company.present? && creates_prospects?
  end

  def creates_prospects? = PROSPECT_CREATORS.include?(config.function&.key)

  PROSPECT_CREATORS = %w[prospects campaign_seller].freeze

  def new_prospect(contact, company)
    org = Organization.build_for(contact, name: company, stage: :prospect)
    return unless org.save

    org.events.create!(action: 'created', data: { to: 'prospect', reason: 'agent' })
    contact.update(organization: org)
    note_new_prospect(org)
  end

  def note_new_prospect(org)
    tracking = @turn.tracking
    conversation = @turn.conversation
    return unless tracking && conversation

    text = "dijo ser de «#{org.name}», que no estaba en Organizaciones: la creé como prospecto y lo ligué. Revísala."
    @turn.after_send { Motor2::Delivery.note(tracking, conversation, "🤖 #{config.name}: #{text}") }
  end
end
