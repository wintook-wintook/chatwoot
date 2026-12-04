# Plan-Servicio-Taller-Equipos T1 — plantillas de tipos de equipo para arrancar rápido (el administrador las ajusta).
#
#   Workshop::Presets.all                 → [{ 'preset' => 'vehicle', 'name' => 'Vehículo', … }]
#   Workshop::Presets.find('machinery')   → el hash listo para EquipmentType.create!
module Workshop::Presets
  ALL = [
    { 'preset' => 'vehicle', 'name' => 'Vehículo', 'plural' => 'Vehículos', 'identifier_label' => 'Placas',
      'meter_unit' => 'km', 'technician_label' => 'Mecánico',
      'fields' => [{ 'key' => 'vin', 'label' => 'VIN (número de serie)', 'type' => 'text' },
                   { 'key' => 'year', 'label' => 'Año', 'type' => 'number' },
                   { 'key' => 'color', 'label' => 'Color', 'type' => 'text' }],
      'intake_items' => [{ 'key' => 'fuel', 'label' => 'Gasolina', 'kind' => 'level', 'required' => true },
                         { 'key' => 'damage', 'label' => 'Golpes o rayones', 'kind' => 'text' },
                         { 'key' => 'damage_photos', 'label' => 'Fotos de golpes', 'kind' => 'photo' },
                         { 'key' => 'spare_tire', 'label' => 'Llanta de refacción y gato', 'kind' => 'yes_no' },
                         { 'key' => 'valuables', 'label' => 'Objetos de valor dentro', 'kind' => 'text' },
                         { 'key' => 'warning_lights', 'label' => 'Testigos encendidos en el tablero', 'kind' => 'text' }] },
    { 'preset' => 'machinery', 'name' => 'Montacargas', 'plural' => 'Montacargas', 'identifier_label' => 'Núm. económico',
      'meter_unit' => 'horas', 'technician_label' => 'Técnico',
      'fields' => [{ 'key' => 'serial', 'label' => 'Serie', 'type' => 'text' },
                   { 'key' => 'capacity', 'label' => 'Capacidad (kg)', 'type' => 'number' },
                   { 'key' => 'power', 'label' => 'Combustible', 'type' => 'list', 'options' => %w[Gas Diésel Eléctrico] }],
      'intake_items' => [{ 'key' => 'fuel', 'label' => 'Combustible o batería', 'kind' => 'level', 'required' => true },
                         { 'key' => 'attachments', 'label' => 'Aditamentos (horquillas, clamp)', 'kind' => 'text' },
                         { 'key' => 'leaks', 'label' => 'Fugas visibles', 'kind' => 'yes_no' },
                         { 'key' => 'photos', 'label' => 'Fotos del equipo', 'kind' => 'photo' }] },
    { 'preset' => 'computer', 'name' => 'Computadora', 'plural' => 'Computadoras', 'identifier_label' => 'Serie',
      'meter_unit' => nil, 'technician_label' => 'Técnico',
      'fields' => [{ 'key' => 'kind', 'label' => 'Tipo', 'type' => 'list', 'options' => %w[Laptop Escritorio Impresora Otro] },
                   { 'key' => 'os', 'label' => 'Sistema', 'type' => 'text' }],
      'intake_items' => [{ 'key' => 'charger', 'label' => 'Trae cargador', 'kind' => 'yes_no', 'required' => true },
                         { 'key' => 'accessories', 'label' => 'Accesorios', 'kind' => 'text' },
                         { 'key' => 'password', 'label' => 'Contraseña de inicio', 'kind' => 'text' },
                         { 'key' => 'backup', 'label' => '¿Respaldamos su información?', 'kind' => 'yes_no' },
                         { 'key' => 'photos', 'label' => 'Fotos del equipo', 'kind' => 'photo' }] }
  ].freeze

  def self.all = ALL

  def self.find(key) = ALL.find { |preset| preset['preset'] == key.to_s }
end
