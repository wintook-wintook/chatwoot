# CrmZeus E1 — traduce los catálogos de Wintook a los ids de CRMZeus por nombre (sin acentos ni mayúsculas): Wintook no
# comparte ids con CRMZeus. Sin coincidencia (o sin valor en Wintook) va la predeterminada de CRMZeus y queda una nota
# cuando Wintook sí tenía valor (en una actualización no se manda nada). Cada catálogo se pide una sola vez por
# instancia (una instancia por guardado).
#
#   matcher = Crmzeus::CatalogMatcher.new(client)
#   matcher.id_for(:customer_type, 'Mayoreo')  # => 12 (TIPO_CLIENTE_ID)
#   matcher.location_ids(city)                 # => { 'CIUDAD_ID' => 5, 'ESTADO_ID' => 2, 'PAIS_ID' => 1 }
#   matcher.notes                              # => ['Giro «Ferretería» no existe en CRMZeus: se mandó «General»']
class Crmzeus::CatalogMatcher
  # tipo => [endpoint, campo id, etiqueta para la nota, opcional (getLst_CondicionPago es nuevo: un CRMZeus viejo da 404)]
  CATALOGS = {
    customer_type: ['getLst_TipoCliente', 'TIPO_CLIENTE_ID', 'Tipo de cliente'],
    rating: %w[getLst_CalificacionOrganizacion CALIFICACION_ID Calificación],
    industry: %w[getLst_Giro GIRO_ID Giro],
    origin: %w[getLst_Origen ORIGEN_ID Origen],
    zone: %w[getLst_ZonaOrganizacion ZONA_CLIENTE_ID Zona],
    currency: %w[getLst_Moneda MONEDA_ID Moneda],
    seller: %w[getLst_Vendedor VENDEDOR_ID Vendedor],
    payment_term: ['getLst_CondicionPago', 'COND_PAGO_ID', 'Condición de pago', true]
  }.freeze
  DEFAULT_FLAGS = %w[ES_PREDET ES_DEFAULT].freeze

  attr_reader :notes

  def initialize(client)
    @client = client
    @rows = {}
    @notes = []
  end

  # fallback: false (actualización) → sin coincidencia regresa nil y no se manda: CRMZeus conserva lo que tenía.
  def id_for(kind, name, fallback: true)
    endpoint, id_field, label, optional = CATALOGS.fetch(kind)
    return if name.blank? && !fallback

    rows = rows_for(endpoint, optional: optional)
    match = find_by_name(rows, name) || default_for(rows, label, name, fallback)
    match&.dig(id_field)
  end

  # Ciudad de Wintook (CrmCity con estado y país) → ids de CRMZeus: país por nombre, su estado por nombre y la ciudad dentro.
  def location_ids(city)
    return {} if city.nil?

    pais, estado, ciudad = find_location(city)
    @notes << "La ciudad «#{place_name(city)}» no existe en CRMZeus" unless ciudad

    { 'PAIS_ID' => pais&.dig('PAIS_ID'), 'ESTADO_ID' => estado&.dig('ESTADO_ID'), 'CIUDAD_ID' => ciudad&.dig('CIUDAD_ID') }.compact
  end

  def self.normalize(text)
    I18n.transliterate(text.to_s).downcase.squish
  end

  private

  def rows_for(endpoint, filters = {}, optional: false)
    @rows[[endpoint, filters]] ||= @client.catalog(endpoint, filters)
  rescue Crmzeus::Client::Error
    raise unless optional

    @rows[[endpoint, filters]] = []
  end

  def find_location(city)
    state = city.state
    pais = find_by_name(rows_for('getLst_Pais'), state&.country&.name)
    estado = pais && find_by_name(rows_for('getLst_Estado', { PAIS_ID: pais['PAIS_ID'] }), state&.name)
    ciudad = estado && find_by_name(rows_for('getLst_Ciudad', { ESTADO_ID: estado['ESTADO_ID'] }), city.name)
    [pais, estado, ciudad]
  end

  def place_name(city)
    [city.name, city.state&.name, city.state&.country&.name].compact.join(', ')
  end

  def find_by_name(rows, name)
    wanted = self.class.normalize(name)
    return if wanted.blank?

    rows.find { |row| self.class.normalize(row['NOMBRE']) == wanted }
  end

  # Sin coincidencia: la predeterminada (solo si fallback) y una nota si Wintook tenía valor.
  def default_for(rows, label, name, fallback)
    default = fallback ? rows.find { |row| default?(row) } : nil
    note_fallback(label, name, default) if name.present?
    default
  end

  def default?(row)
    DEFAULT_FLAGS.any? { |flag| row[flag].to_s.casecmp('S').zero? }
  end

  def note_fallback(label, name, fallback)
    @notes << if fallback
                "#{label} «#{name}» no existe en CRMZeus: se mandó «#{fallback['NOMBRE']}»"
              else
                "#{label} «#{name}» no existe en CRMZeus"
              end
  end
end
