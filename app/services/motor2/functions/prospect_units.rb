# frozen_string_literal: true

# «Atención a prospectos» — el Inventario de unidades y cómo ofrece (Plan-Venta-Unidades U2). Solo esta función: Atención
# a clientes y el Vendedor de campaña usan Motor2::Functions::ProspectPrices sin esto.
#   price_source 'units'          lo que vende está en el Inventario (Motor2::Skills::Units)
#   units_too / unit_type_ids     el Inventario además del Catálogo o la hoja; qué tipos ofrece (vacío = todos)
#   offer_count                   cuántas opciones a la vez (1 a 5, 10 o 20; sin contestar, 3 / «2 o 3»)
#   price_mode                    always · asked (solo si lo pregunta) · advisor (los da un asesor)
#   photos_mode                   cover (la portada al ofrecer) · ask (solo si las pide) · none
#   no_match                      similar (lo más parecido) · similar_ask (lo más parecido y pregunta) · ask (dice que no hay y
#                                 pregunta) · advisor (lo pasa a un asesor)
# Sirven a Recomendar (Catálogo) y a Unidades; sin contestar, todo queda como siempre.
# appointment_kind 'unidad': una visita con el nombre de la del tipo («prueba de manejo de la unidad que le interesó»).
module Motor2::Functions::ProspectUnits
  PRICE_MODES = %w[always asked advisor].freeze
  PHOTO_MODES = %w[cover ask none].freeze
  NO_MATCH = %w[similar similar_ask ask advisor].freeze

  def price_source
    answer(:price_source).to_s == 'units' ? 'units' : super
  end

  # Cómo ofrece: solo lo que la empresa contestó.
  def offer_settings
    { 'count' => answer(:offer_count).to_i.positive? ? answer(:offer_count).to_i.clamp(1, Motor2::Skills::OfferList::MAX_COUNT) : nil,
      'price' => effective_price_mode, 'photos' => answer(:photos_mode).presence_in(PHOTO_MODES),
      'no_match' => answer(:no_match).presence_in(NO_MATCH) }.compact
  end

  # Con el módulo prendido y elegido como fuente (o además de otra).
  def units_on?
    return false unless answers_doubts? && config.account.capability?(:unit_inventory)

    price_source == 'units' || (answer(:units_too) == true && price_source != 'none')
  end

  def unit_type_ids = Array(answer(:unit_type_ids)).map(&:to_i).select(&:positive?)

  def units_skill = { 'on' => units_on?, 'type_ids' => unit_type_ids }.merge(offer_settings)

  def unit_types
    @unit_types ||= UnitSales::AgentSearch.new(config.account, type_ids: unit_type_ids).types
  end

  def appointment_kind
    kind = answer(:appointment_kind).presence_in(Motor2::Functions::Prospects::APPOINTMENT_KINDS) || 'llamada'
    kind == 'unidad' ? 'visita' : kind
  end

  def appointment_label
    return unless answer(:appointment_kind) == 'unidad' && units_on? && unit_types.any?

    "#{unit_types.map { |t| t.visit_label.downcase }.uniq.join(' o ')} de la unidad que le interesó (anótala en notas)"
  end

  def source_line
    return super unless price_source == 'units'

    "- Lo que vende: piezas únicas de su Inventario (#{type_names}); búscalas SOLO con buscar_unidades, con sus precios tal cual."
  end

  def extra_price_lines
    [units_line, price_mode_line, quote_flow_line].compact
  end

  private

  def type_names = unit_types.map(&:plural_name).join(', ').presence || 'unidades'

  def units_line
    return unless units_on? && price_source != 'units'

    "- También vende piezas únicas de su Inventario (#{type_names}): esas búscalas con buscar_unidades."
  end

  def price_mode_line
    case effective_price_mode
    when 'advisor' then '- Precios: NO los das; si pregunta un precio, dile que un asesor se lo da y sigue con lo tuyo.'
    when 'asked' then '- Precios: dalos solo si el cliente los pregunta.'
    end
  end
end
