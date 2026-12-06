# frozen_string_literal: true

# Plan-Venta-Unidades U1 — plantillas de tipos de unidad para arrancar rápido (el administrador las ajusta), como
# Workshop::Presets. Cada una trae sus palabras (cómo le dice el negocio a la unidad, a su clave, a la visita y a dónde
# está) y sus campos con tipo: los números permiten buscar por rangos («del 2020 para arriba», «más de 150 m²»).
# 'title' => true: el campo entra al título que se arma solo («Kia Forte 2021 gris»), con su prefix / suffix
# («Mz 3», «160 m²»).
#
#   UnitSales::Presets.all            → [{ 'preset' => 'car', 'name' => 'Auto', … }]
#   UnitSales::Presets.find('lot')    → el hash listo para UnitType.create!
module UnitSales::Presets
  # extra: title (bool), options ([]), prefix / suffix (lo que va antes y después en el título), aliases.
  def self.field(key, label, type = 'text', **extra)
    { 'key' => key, 'label' => label, 'type' => type, 'title' => extra.fetch(:title, false), 'options' => extra.fetch(:options, []),
      'prefix' => extra[:prefix], 'suffix' => extra[:suffix], 'aliases' => extra[:aliases] }.compact
  end

  ALL = [
    { 'preset' => 'car', 'name' => 'Auto', 'plural' => 'Autos', 'identifier_label' => 'Núm. de inventario',
      'aliases' => %w[carro carros coche coches vehículo vehículos auto autos],
      'visit_label' => 'Prueba de manejo', 'location_label' => 'Sucursal',
      'fields' => [field('brand', 'Marca', title: true), field('model', 'Submarca', title: true),
                   field('version', 'Versión'), field('year', 'Año', 'number', title: true),
                   field('km', 'Kilometraje', 'number'), field('color', 'Color', title: true),
                   field('body', 'Tipo', 'list', options: ['Sedán', 'Hatchback', 'SUV', 'Pick up', 'Van', 'Coupé'],
                                                 aliases: { 'Pick up' => ['troca', 'picop', 'pickup', 'camioneta de carga'],
                                                            'SUV' => %w[camioneta suvs], 'Hatchback' => %w[hatch] }),
                   field('transmission', 'Transmisión', 'list', title: true, options: %w[Automática Manual]),
                   field('fuel', 'Combustible', 'list', options: %w[Gasolina Diésel Híbrido Eléctrico]),
                   field('vin', 'VIN (número de serie)'), field('owners', 'Dueños anteriores', 'number')] },
    { 'preset' => 'lot', 'name' => 'Lote', 'plural' => 'Lotes', 'identifier_label' => 'Manzana y lote',
      'aliases' => %w[terreno terrenos predio predios],
      'visit_label' => 'Recorrido', 'location_label' => 'Ubicación',
      'fields' => [field('development', 'Desarrollo', title: true), field('block', 'Manzana', title: true, prefix: 'Mz'),
                   field('lot', 'Lote', title: true, prefix: 'Lote'),
                   field('area', 'm²', 'number', title: true, suffix: 'm²'),
                   field('front', 'Frente (m)', 'number'), field('depth', 'Fondo (m)', 'number'),
                   field('land_use', 'Uso de suelo', 'list', options: %w[Habitacional Comercial Mixto Campestre]),
                   field('services', 'Servicios (agua, luz, drenaje)'),
                   field('price_m2', 'Precio por m²', 'number')] },
    { 'preset' => 'property', 'name' => 'Propiedad', 'plural' => 'Propiedades', 'identifier_label' => 'Clave',
      'aliases' => %w[casa casas departamento departamentos depa depas inmueble inmuebles local locales],
      'visit_label' => 'Visita', 'location_label' => 'Dirección',
      'fields' => [field('kind', 'Tipo', 'list', title: true, options: %w[Casa Departamento Local Oficina Bodega]),
                   field('neighborhood', 'Colonia', title: true), field('bedrooms', 'Recámaras', 'number', title: true, suffix: 'rec.'),
                   field('bathrooms', 'Baños', 'number'), field('built_m2', 'm² construidos', 'number'),
                   field('land_m2', 'm² de terreno', 'number'), field('levels', 'Niveles', 'number'),
                   field('parking', 'Estacionamientos', 'number'), field('amenities', 'Amenidades')] },
    { 'preset' => 'machinery', 'name' => 'Equipo', 'plural' => 'Equipos', 'identifier_label' => 'Serie',
      'aliases' => %w[maquinaria máquina máquinas],
      'visit_label' => 'Demostración', 'location_label' => 'Patio',
      'fields' => [field('kind', 'Tipo de equipo', title: true), field('brand', 'Marca', title: true),
                   field('model', 'Modelo', title: true), field('year', 'Año', 'number', title: true),
                   field('hours', 'Horas de uso', 'number'), field('capacity', 'Capacidad')] }
  ].freeze

  def self.all = ALL

  def self.find(key) = ALL.find { |preset| preset['preset'] == key.to_s }
end
