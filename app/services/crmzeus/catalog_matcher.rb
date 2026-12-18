# CrmZeus E1 — traduce los catálogos de Wintook a los ids de CRMZeus por nombre (sin acentos ni mayúsculas): Wintook no
# comparte ids con CRMZeus. Sin coincidencia (o sin valor en Wintook) va la predeterminada de CRMZeus y queda una nota
# cuando Wintook sí tenía valor (en una actualización no se manda nada). En un catálogo obligatorio sin predeterminada el alta
# manda la de contado o la primera, con nota. Cada catálogo se pide una sola vez por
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
  # Obligatorios en CRMZeus: si el ERP no marca ninguna predeterminada (SAE no la tiene en condiciones de pago) el alta manda
  # una elegida por Wintook (#substitute_for) en lugar de nada, para que no falle con «COND_PAGO_ID null».
  REQUIRED = %i[customer_type currency payment_term].freeze
  CASH_NAME = 'contado'.freeze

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
    match = find_by_name(rows, name) || default_for(rows, label, name, fallback: fallback, required: fallback && REQUIRED.include?(kind))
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

  # CRMZeus puede tener el mismo país o estado repetido («MEXICO», «México», «MÉXICO»…, 2026-12-18): se prueban todos los
  # que coinciden hasta encontrar la ciudad; si no está en ninguno, el primer país y estado que coinciden.
  def find_location(city)
    paises = all_by_name(rows_for('getLst_Pais'), city.state&.country&.name)
    pairs = state_pairs(paises, city.state&.name)
    pairs.each do |pais, estado|
      ciudad = find_by_name(rows_for('getLst_Ciudad', { ESTADO_ID: estado['ESTADO_ID'] }), city.name)
      return [pais, estado, ciudad] if ciudad
    end
    pairs.first || [paises.first]
  end

  # [[país, estado], …] de los estados que se llaman como el de Wintook en cada país que coincide.
  def state_pairs(paises, state_name)
    paises.flat_map do |pais|
      all_by_name(rows_for('getLst_Estado', { PAIS_ID: pais['PAIS_ID'] }), state_name).map { |estado| [pais, estado] }
    end
  end

  def place_name(city)
    [city.name, city.state&.name, city.state&.country&.name].compact.join(', ')
  end

  def find_by_name(rows, name)
    all_by_name(rows, name).first
  end

  def all_by_name(rows, name)
    wanted = self.class.normalize(name)
    return [] if wanted.blank?

    rows.select { |row| self.class.normalize(row['NOMBRE']) == wanted }
  end

  # Sin coincidencia: la predeterminada (solo si fallback) y una nota si Wintook tenía valor. En un catálogo obligatorio sin
  # predeterminada (SAE en condiciones de pago) va una sustituta y la nota siempre: la eligió Wintook, no el ERP.
  def default_for(rows, label, name, fallback:, required:)
    default = fallback ? rows.find { |row| default?(row) } : nil
    return substitute_for(rows, label, name) if default.nil? && required && rows.any?

    note_fallback(label, name, default) if name.present?
    default
  end

  # La de contado (DIAS_PLAZO 0, mejor si se llama «Contado») o, si no hay, la primera.
  def substitute_for(rows, label, name)
    cash = rows.select { |row| row.key?('DIAS_PLAZO') && row['DIAS_PLAZO'].to_i.zero? }
    pick = cash.find { |row| self.class.normalize(row['NOMBRE']) == CASH_NAME } || cash.first || rows.first
    note_substitute(label, name, pick)
    pick
  end

  def note_substitute(label, name, pick)
    missing = name.present? ? "#{label} «#{name}» no existe en CRMZeus y no tiene predeterminada" : "#{label}: CRMZeus no tiene predeterminada"
    @notes << (pick ? "#{missing}, se mandó «#{pick['NOMBRE']}»" : missing)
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
