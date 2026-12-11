# frozen_string_literal: true

# Agentes listos (2026-12-10) — la bienvenida de un agente 2.0.
#
#   · Variables: {{contacto}} (el primer nombre del cliente) y {{agente}} (el nombre que ve el cliente,
#     customer_display_name). Si el cliente no tiene nombre de verdad (vacío o un teléfono), {{contacto}} se quita:
#     «¡Hola {{contacto}}!» → «¡Hola!». Sin nombre del agente, {{agente}} → «el asistente».
#   · Por omisión: al crear un agente de Atención a prospectos o a clientes, según su negocio (el nombre de la
#     empresa y lo que vende) y de tú o de usted según el tono de «Cómo habla tu empresa». La de prospectos no
#     termina en pregunta: la primera pregunta la pone su lista.
#
#   Motor2::Welcome.render(text, contact:, agent_name:) → el texto listo para mandar
#   Motor2::Welcome.default_text(account, kind, answers = {}) → la bienvenida por omisión ('' si la función no lleva)
module Motor2::Welcome
  KINDS = %w[prospects customers].freeze
  CONTACT = /\{\{\s*contacto\s*\}\}/i
  AGENT = /\{\{\s*agente\s*\}\}/i
  NO_AGENT_NAME = 'el asistente'
  MAX_WHAT = 80

  module_function

  def render(text, contact: nil, agent_name: nil)
    out = text.to_s
    return out if out.blank?

    first = first_name(contact)
    # Sin nombre: «¡Hola {{contacto}}!» → «¡Hola!» y «¡Gracias, {{contacto}}!» → «¡Gracias!».
    out = first ? out.gsub(CONTACT, first) : out.gsub(/,?[ \t]*#{CONTACT.source}/i, '')
    out = out.gsub(AGENT, agent_name.to_s.squish.presence || NO_AGENT_NAME)
    # Lo que queda suelto al quitar el nombre: «, soy…» al inicio, «Hola !».
    out.sub(/\A[\s,;:]+/, '').gsub(/[ \t]+([,.;:!?])/, '\1')
  end

  # El primer nombre si parece nombre de persona (con letras y sin números); si no, nil.
  def first_name(contact)
    token = contact.respond_to?(:name) ? contact.name.to_s.strip.split(/\s+/).first.to_s : ''
    return nil if token.blank? || token.match?(/\d/) || !token.match?(/\p{L}/)

    token[0].upcase + token[1..]
  end

  # El mensaje final por omisión de «Atención a prospectos» y «a clientes» (Motor2::Functions::ProspectClosing): sirve con cualquier
  # combinación, porque la frase cuya variable no se llena (sin cita, sin asesor) se quita. [de tú, de usted]
  CLOSINGS = {
    'qualified' => ['¡Gracias, {{contacto}}! Ya tengo todo lo que necesito. Tu cita quedó para el {{cita}}. {{asesor}} te ' \
                    'escribe {{cuando}} para darte seguimiento. 🙌',
                    '¡Gracias, {{contacto}}! Ya tengo todo lo que necesito. Su cita quedó para el {{cita}}. {{asesor}} le ' \
                    'escribe {{cuando}} para darle seguimiento. 🙌'],
    'handoff' => ['Claro, {{contacto}}. {{asesor}} te escribe {{cuando}} para ayudarte.',
                  'Claro, {{contacto}}. {{asesor}} le escribe {{cuando}} para ayudarle.'],
    # «Atención a clientes»: al levantar su caso.
    'case' => ['Listo, {{contacto}}. Tu caso quedó registrado con el folio {{folio}}. El equipo le da seguimiento y te avisamos ' \
               'por aquí. 🙌',
               'Listo, {{contacto}}. Su caso quedó registrado con el folio {{folio}}. El equipo le da seguimiento y le avisamos ' \
               'por aquí. 🙌']
  }.freeze

  def default_closing(account, kind)
    texts = CLOSINGS[kind.to_s]
    return '' unless texts

    usted?(account) ? texts.last : texts.first
  end

  def usted?(account) = AgentBase::CompanyVoice.tone_form(AgentBase::CompanyVoice.get(account)['tone']) == 'usted'

  def default_text(account, kind, answers = {})
    return '' unless KINDS.include?(kind.to_s)

    usted = usted?(account)
    company = account.name.to_s.squish
    intro = "¡Hola {{contacto}}! 👋 Soy {{agente}}#{" de #{company}" if company.present?}."
    [intro, closing(kind.to_s, what(account, answers), usted)].join(' ')
  end

  def closing(kind, what, usted)
    return (usted ? 'Estoy para ayudarle. ¿En qué le puedo apoyar?' : 'Estoy para ayudarte. ¿En qué te puedo apoyar?') unless kind == 'prospects'

    if what.present?
      usted ? "Con gusto le doy información sobre #{what}." : "Con gusto te doy información sobre #{what}."
    else
      usted ? 'Con gusto le ayudo a encontrar lo que busca.' : 'Con gusto te ayudo a encontrar lo que buscas.'
    end
  end

  # «Qué vende»: el del agente o el de la empresa; la primera frase, corta y en minúscula para ir a media oración.
  def what(account, answers)
    raw = answers.to_h['business_what'].presence || AgentBase::BusinessData.get(account).dig('fixed', 'what')
    text = raw.to_s.split(/[\n.]/).first.to_s.squish
    return '' if text.blank? || text.length > MAX_WHAT

    text.match?(/\A\p{Lu}\p{Ll}/) ? text[0].downcase + text[1..] : text
  end
end
