# CrmZeus E5 — CRMZeus avisa que cambió un cliente ligado (body de v2/org/upd_Organizacion + el nombre de cada catálogo) y
# Wintook lo aplica a su organización y a su domicilio principal. Wintook no comparte ids con CRMZeus: los catálogos se
# buscan por nombre (sin acentos ni mayúsculas); el que no existe en Wintook se conserva y queda una nota. No se manda de
# regreso a CRMZeus (eso solo lo hace el formulario con crmzeus_sync).
#
# Reglas:
#   - Campo que no viene: no se toca. Campo en null: se borra, salvo los que Wintook exige o ligan (nombre comercial,
#     clave, calle, ciudad, vendedor = responsable): esos se conservan.
#   - CLAVE con espacios de Microsip se recorta; si otra organización ya la usa, se conserva la suya y queda nota. Igual el RFC.
#   - Ciudad: país, estado y ciudad por nombre (con repetidos, prueba todos); si el estado existe y la ciudad no, se agrega.
#   - Queda en la bitácora a nombre del usuario del token (action 'crmzeus_update', data: { fields:, notes: }).
#
#   - Organización nueva o recién ligada (Crmzeus::IncomingCustomerLocator): nombre = comercial o razón social; responsable
#     = el vendedor si coincide, si no el usuario del token. Ciudad, estado o país que falten se agregan.
#
#   - Prospectos (2026-12-19): TIPO_ORG 2 = prospecto, 1 (o sin TIPO_ORG) = cliente. Si llega como cliente uno que en Wintook
#     es prospecto (lo convirtieron en CRMZeus), pasa a cliente con su evento de etapa. Al revés no se regresa: queda nota.
#
#   Crmzeus::IncomingCustomer.new(organization, body, user, mode: :created).apply!  # => notas (lanza RecordInvalid)
class Crmzeus::IncomingCustomer
  # Campo de CRMZeus → atributo de la organización (y largo máximo de Wintook para los de texto).
  TEXT_FIELDS = {
    'RAZON_SOCIAL' => [:legal_name, 100], 'CORREO_ENVIO' => [:invoice_email, nil], 'USO_CFDI' => [:cfdi_use, 4],
    'FORMA_PAGO_SAT' => [:sat_payment_form, 3], 'CAUSA_SUSP' => [:suspension_reason, 250]
  }.freeze
  # Los que se convierten: campo → [atributo, tipo].
  CONVERTED_FIELDS = {
    'COBRAR_IMPTOS' => [:charge_taxes, :boolean], 'RETIENE_IMPTOS' => [:withholds_taxes, :boolean],
    'RESPETAR_VENDEDOR' => [:respect_seller, :boolean], 'LIMITE_CREDITO' => [:credit_limit, :decimal],
    'FECHA_SUSP' => [:suspended_on, :date], 'TELEFONO1' => [:phone_number, :text], 'EMAIL' => [:email, :text]
  }.freeze
  # Catálogo (nombre en el body) → [atributo, de dónde sale]. El vendedor es el responsable (usuario de la cuenta).
  CATALOGS = {
    'TIPO_CLIENTE' => [:customer_type, :lookup], 'CALIFICACION' => [:rating, :lookup], 'ZONA_CLIENTE' => [:zone, :lookup],
    'GIRO' => [:industry, :lookup], 'ORIGEN' => [:origin, :lookup], 'MONEDA' => [:currency, :currency],
    'COND_PAGO' => [:payment_term, :payment_term], 'VENDEDOR' => [:owner, :user]
  }.freeze
  CATALOG_LABELS = {
    'TIPO_CLIENTE' => 'Tipo de cliente', 'CALIFICACION' => 'Calificación', 'ZONA_CLIENTE' => 'Zona', 'GIRO' => 'Giro',
    'ORIGEN' => 'Origen', 'MONEDA' => 'Moneda', 'COND_PAGO' => 'Condición de pago', 'VENDEDOR' => 'Vendedor'
  }.freeze
  ADDRESS_FIELDS = {
    'NUM_EXTERIOR' => [:exterior_number, 10], 'NUM_INTERIOR' => [:interior_number, 10], 'COLONIA' => [:neighborhood, 100],
    'POBLACION' => [:town, 100], 'REFERENCIA' => [:reference, 100], 'CODIGO_POSTAL' => [:postal_code, 10],
    'TELEFONO2' => [:phone2, 35]
  }.freeze
  FIELDS = (%w[TIPO_ORG CLIENTE_ID CLAVE NOMBRE_COMERCIAL RFC_CURP ESTATUS NOMBRE_CALLE CIUDAD ESTADO PAIS] +
            TEXT_FIELDS.keys + CONVERTED_FIELDS.keys + CATALOGS.keys + ADDRESS_FIELDS.keys).freeze
  # TIPO_ORG que acepta Wintook: 1 cliente, 2 prospecto (sin TIPO_ORG = cliente, como antes del 2026-12-19).
  TIPOS_ORG = [nil, 1, 2].freeze

  attr_reader :notes

  # nil si no viene; :invalid si no es un número.
  def self.tipo_org(body)
    value = body.to_h.stringify_keys['TIPO_ORG'].to_s.strip
    value.empty? ? nil : Integer(value, exception: false) || :invalid
  end

  def self.valid_tipo_org?(body) = TIPOS_ORG.include?(tipo_org(body))

  def self.prospect?(body) = tipo_org(body) == 2

  def initialize(organization, body, user, mode: :updated)
    @organization = organization
    @mode = mode
    @account = organization.account
    @body = body.to_h.stringify_keys.slice(*FIELDS)
    @user = user
    @notes = []
  end

  def apply!
    assign_general
    assign_catalogs
    assign_address
    check_stage
    changed = changed_fields
    save!(changed)
    notes
  end

  private

  attr_reader :organization, :account, :body

  def given?(field) = body.key?(field)

  def text(field, max = nil)
    value = body[field].to_s.strip.presence
    max && value ? value.first(max) : value
  end

  def new_link? = @mode != :updated

  def prospect? = self.class.prospect?(body)

  # Cliente en CRMZeus y prospecto en Wintook: se convierte al guardar (evento de etapa). Al revés solo nota.
  def check_stage
    @convert = !prospect? && organization.prospect? && organization.persisted?
    @notes << 'En Kontrolya CRM Administrativo es prospecto; en Wintook sigue como cliente' if prospect? && organization.customer?
  end

  # Nombre comercial; una nueva sin él toma la razón social.
  def assign_name
    name = text('NOMBRE_COMERCIAL', 200)
    name ||= text('RAZON_SOCIAL', 200) if organization.name.blank?
    organization.name = name if name
  end

  def assign_general
    assign_name
    TEXT_FIELDS.each { |field, (attribute, max)| organization[attribute] = text(field, max) if given?(field) }
    CONVERTED_FIELDS.each { |field, (attribute, type)| organization[attribute] = convert(type, field) if given?(field) }
    assign_status
    assign_unique(:key, 'CLAVE', 'Clave', 20)
    assign_unique(:tax_id, 'RFC_CURP', 'RFC', 18)
  end

  def convert(type, field)
    value = body[field]
    case type
    when :boolean then value == true || %w[S s 1 true].include?(value.to_s)
    when :decimal then value.to_d
    when :date then date(value)
    else text(field)
    end
  end

  def date(value)
    Date.iso8601(value.to_s.first(10))
  rescue ArgumentError
    nil
  end

  def assign_status
    return unless given?('ESTATUS')

    status = Organization.statuses.key(body['ESTATUS'].to_s.strip.upcase)
    status ? organization.status = status : @notes << "Estatus «#{body['ESTATUS']}» no existe en Wintook"
  end

  # Clave y RFC: únicos por cuenta. Vacíos se conservan (la clave liga; el RFC vacío sí se borra).
  def assign_unique(attribute, field, label, max)
    return unless given?(field)

    value = text(field, max)
    return organization[attribute] = nil if value.nil? && attribute == :tax_id
    return if value.nil?

    taken = account.organizations.where.not(id: organization.id).exists?(["lower(#{attribute}) = ?", value.downcase])
    taken ? @notes << "#{label} «#{value}» ya la usa otra organización de Wintook" : organization[attribute] = value
  end

  def assign_catalogs
    CATALOGS.each { |field, (attribute, source)| assign_catalog(field, attribute, source) if given?(field) }
    organization.owner ||= @user if new_link? # sin vendedor que coincida: quien guardó en CRMZeus
  end

  def assign_catalog(field, attribute, source)
    name = text(field)
    return organization.public_send("#{attribute}=", nil) if name.nil? && attribute != :owner # el responsable no se borra
    return if name.nil?

    match = find_by_name(candidates(source, attribute), name)
    match ? organization.public_send("#{attribute}=", match) : @notes << "#{CATALOG_LABELS[field]} «#{name}» no existe en Wintook"
  end

  def candidates(source, attribute)
    case source
    when :lookup then CrmLookup.where(account_id: account.id, kind: attribute)
    when :currency then CrmCurrency.where(account_id: account.id)
    when :payment_term then PaymentTerm.where(account_id: account.id)
    else account.users
    end
  end

  def find_by_name(records, name)
    all_by_name(records, name).first
  end

  def all_by_name(records, name)
    wanted = Crmzeus::CatalogMatcher.normalize(name)
    records.select { |record| Crmzeus::CatalogMatcher.normalize(record.name) == wanted }
  end

  def address
    @address ||= organization.addresses.find(&:is_primary?) || organization.addresses.build(account: account, is_primary: true)
  end

  def assign_address
    address.street = text('NOMBRE_CALLE', 100) if text('NOMBRE_CALLE') # la calle es obligatoria ligado: vacía se conserva
    ADDRESS_FIELDS.each { |field, (attribute, max)| address[attribute] = text(field, max) if given?(field) }
    address.phone = text('TELEFONO1', 35) if given?('TELEFONO1')
    address.email = text('EMAIL') if given?('EMAIL')
    address.tax_id = organization.tax_id if given?('RFC_CURP')
    assign_city
  end

  def assign_city
    city, created = Crm::Locations.city(account, city: text('CIUDAD'), state: text('ESTADO'), country: text('PAIS'))
    return unless city

    @notes << "Se agregó la ciudad «#{place}» a Wintook" if created
    address.city = city
  end

  def place = [text('CIUDAD'), text('ESTADO'), text('PAIS')].compact.join(', ')

  def changed_fields
    fields = organization.changed - %w[updated_by_id]
    fields += address.changed.map { |field| "address.#{field}" } if address.new_record? || address.changed?
    fields
  end

  def save!(changed)
    organization.updated_by = @user
    organization.created_by ||= @user
    Organization.transaction do
      save_new_city # antes que el domicilio: ligado exige city_id
      organization.save!
      address.save! if address.new_record? || address.changed?
      # rubocop:disable Rails/SkipsModelValidations
      organization.update_columns(crmzeus_synced_at: Time.current, crmzeus_error: nil)
      # rubocop:enable Rails/SkipsModelValidations
      record_event(changed)
      organization.change_stage!(:customer, @user, data: { crmzeus_id: organization.crmzeus_id }) if @convert
    end
  end

  def save_new_city
    return unless address.city&.new_record?

    address.city.save!
    address.city_id = address.city.id
  end

  def record_event(changed)
    return if changed.empty? && notes.empty?

    data = { mode: (@mode.to_s if new_link?), fields: changed, notes: notes.presence }.compact
    organization.events.create!(user: @user, action: 'crmzeus_update', data: data)
  end
end
