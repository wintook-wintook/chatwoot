# Agente de soporte · capa ③ «probar sin guardar» (docs/agente_soporte_plan.md F1, D10): valida los datos que el
# usuario quiere guardar en un contacto o una organización, con las mismas reglas del sistema, SIN guardar nada.
#   Support::Checks::TryRecord.new(account:, user:, grant:).call(kind: 'contact', attrs: { email: '…' }, id: nil)
# Si un correo/teléfono/RFC ya está en otro registro, dice cuál solo si la persona puede verlo (Access::Grant).
# Los códigos son los mismos que los de «lo que te salió en pantalla» (screen.contacts.create.email_taken), así una
# solución aprendida en uno sirve para el otro.
class Support::Checks::TryRecord
  include Assistant::ToolScopes # contacts / organizations como los ve en pantalla

  KINDS = {
    'contact' => { model: Contact, resource: 'contacts', attrs: %w[name email phone_number identifier] },
    'organization' => { model: Organization, resource: 'organizations', attrs: %w[name tax_id key legal_name] }
  }.freeze
  # Campos únicos → cómo buscar quién ya lo tiene.
  UNIQUE = { 'email' => :email, 'phone_number' => :phone_number, 'identifier' => :identifier, 'name' => :name,
             'tax_id' => :tax_id, 'key' => :key }.freeze

  def initialize(account:, user:, grant:)
    @account = account
    @user = user
    @grant = grant
  end

  def call(kind:, attrs:, id: nil)
    spec = KINDS.fetch(kind.to_s) { raise ArgumentError, 'Solo puedo probar contactos u organizaciones.' }
    raise ArgumentError, 'Faltan los datos que quería guardar: pídeselos.' if attrs.to_h.compact_blank.empty?

    target = "Probar sin guardar: #{kind == 'contact' ? 'contacto' : 'organización'}"
    denied = permission_finding
    return Support::Report.new(check: 'screen', target: target, findings: [denied]) if denied

    record = build(spec, attrs, id)
    findings = if record.valid?
                 [ok_finding]
               else
                 error_findings(spec, record, id ? 'update' : 'create')
               end
    Support::Report.new(check: 'screen', target: target, findings: findings)
  end

  private

  def permission_finding
    unless @grant.allowed?(:clients)
      return Support::Finding.new(code: 'permission.clients.no_access', status: 'fail', title: 'No tienes acceso a Clientes',
                                  action: 'Pídele a tu Administrador que te dé el área Clientes.')
    end
    return if @grant.writable?(:clients)

    Support::Finding.new(code: 'permission.clients.read_only', status: 'fail', title: 'En Clientes solo puedes ver, no guardar',
                         action: 'Pídele a tu Administrador que te dé permiso de escribir en Clientes.')
  end

  def build(spec, attrs, id)
    values = attrs.to_h.stringify_keys.slice(*spec[:attrs])
    if id
      scope = spec[:model] == Contact ? contacts : organizations
      scope.find(id).tap { |record| record.assign_attributes(values) }
    else
      spec[:model].new(values.merge('account_id' => @account.id))
    end
  end

  def error_findings(spec, record, action)
    fields = Support::ErrorEvents.fields_from(record.errors.details)
    fields.map do |field|
      reason = field['attribute'] == 'base' ? 'base' : "#{field['attribute']}_#{field['error']}"
      message = record.errors.full_messages_for(field['attribute'].to_sym).first
      Support::Finding.new(code: "screen.#{spec[:resource]}.#{action}.#{reason}", status: 'fail',
                           title: message.presence || 'Un dato no es válido',
                           detail: (owner_text(spec, record, field) if field['error'] == 'taken'),
                           **Support::ScreenTexts.hint(spec[:resource], reason, [field]))
    end
  end

  # Quién ya tiene ese dato: con nombre si lo puede ver; si no, sin nombre.
  def owner_text(spec, record, field)
    column = UNIQUE[field['attribute']]
    return unless column

    value = record[column]
    existing = @account.public_send(spec[:resource]).where.not(id: record.id).where("lower(#{column}::text) = ?", value.to_s.downcase).first
    return unless existing

    visible_scope = spec[:model] == Contact ? contacts : organizations
    return 'Lo tiene un registro que no tienes a la vista (puede estar asignado a otro agente).' unless visible_scope.exists?(id: existing.id)

    "Lo tiene «#{existing.name.presence || "##{existing.id}"}» (##{existing.id})."
  end

  def ok_finding
    Support::Finding.new(code: 'screen.try_record.ok', status: 'ok', title: 'Con estos datos sí se puede guardar',
                         detail: 'Si aún no se guarda, dime qué mensaje te sale.')
  end
end
