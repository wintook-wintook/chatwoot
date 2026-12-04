# frozen_string_literal: true

# «Atención a clientes» › Qué atiende › Taller (Plan-Servicio-Taller-Equipos, agente del taller): un área más, con
# pestaña solo si la cuenta tiene el taller activo (Workshop::Setup.case_type_for). Lo que eligió la empresa, en
# answers['workshop']:
#
#   on, examples_yes [], examples_no [], rules, hours   como las demás áreas (Motor2::Functions::CustomerAreas)
#   status           contesta cómo va su equipo (etapa, fecha promesa, refacciones, liga de su orden y la
#                    cotización por autorizar)                                         · por omisión sí
#   booking          agenda la entrada al taller (registra el equipo y la falla; la cita la pone la habilidad de citas)
#   booking_user_ids con quién se agenda (personas con Google conectado) · booking_minutes cuánto dura
#   readings         anota el kilometraje u horas que diga el cliente                  · por omisión sí
#   warranty         «volvió a fallar»: revisa la garantía y, si sigue, lo pasa al taller  · por omisión sí
#   overdue_handoff  si la fecha promesa ya pasó, lo pasa a una persona                · por omisión sí
#   user_id/team_id  a quién se pasa lo del taller (si no, al general)
#   pickup           horario y dirección para recoger (si no, los de «Tu empresa»)
#
# Lo del taller es un área más para el clasificador (Motor2::Triage): «¿ya está mi carro?» no es Soporte.
module Motor2::Functions::CustomerWorkshop
  FLAGS = { 'status' => true, 'booking' => false, 'readings' => true, 'warranty' => true, 'overdue_handoff' => true }.freeze
  MINUTES = 30
  AREA = {
    'key' => 'workshop', 'title' => 'Taller',
    'when' => 'su equipo (vehículo, máquina, aparato) en el taller: cómo va, si ya está, cuándo lo entregan, ir a recogerlo, ' \
              'traerlo a servicio o a revisar, su kilometraje u horas de uso, o que volvió a fallar después de un trabajo',
    'examples_yes' => ['¿Ya está mi carro?', '¿Cómo va mi camioneta?', '¿A qué hora paso por él?', 'Quiero llevar mi carro a servicio',
                       'Mi camioneta hace un ruido, la quiero llevar', 'Ya tiene 45,000 km', 'Volvió a fallar lo que le arreglaron'],
    'examples_no' => ['Mi factura tiene mal el RFC', '¿Cuánto cuesta una afinación?']
  }.freeze

  module_function

  def sanitize(raw)
    raw = Motor2::Sanitizer.plain(raw)
    flags(raw).merge('booking_user_ids' => ids(raw['booking_user_ids']), 'booking_minutes' => minutes(raw['booking_minutes']),
                     'user_id' => raw['user_id'].to_s.presence&.to_i, 'team_id' => raw['team_id'].to_s.presence&.to_i,
                     'pickup' => raw['pickup'].to_s.strip.first(500))
              .merge(area_fields(raw))
  end

  # Lo que tiene igual que las demás áreas: prendida, ejemplos de sí y no, reglas y horario.
  def area_fields(raw)
    { 'on' => raw.key?('on') ? ActiveModel::Type::Boolean.new.cast(raw['on']) == true : true,
      'examples_yes' => examples(raw, 'examples_yes'), 'examples_no' => examples(raw, 'examples_no') }
      .merge(Motor2::Functions::CustomerAreas.own_rules(raw))
  end

  def examples(raw, field)
    list = raw.key?(field) ? Array(raw[field]) : AREA[field]
    list.map { |e| e.to_s.squish.first(200) }.compact_blank.uniq.first(Motor2::Functions::CustomerAreas::MAX_EXAMPLES)
  end

  def flags(raw) = FLAGS.to_h { |k, v| [k, raw.key?(k) ? ActiveModel::Type::Boolean.new.cast(raw[k]) == true : v] }

  def ids(list) = Array(list).map(&:to_i).select(&:positive?).uniq.first(20)

  def minutes(value) = value.to_i.positive? ? value.to_i.clamp(15, 480) : MINUTES

  def active?(account) = Workshop::Setup.active?(account)

  # El área «Taller» para el clasificador y para pasar a una persona (con sus ejemplos, reglas, horario y responsable).
  def area(saved)
    AREA.merge(saved.slice('examples_yes', 'examples_no', 'rules', 'hours', 'user_id', 'team_id').compact)
  end

  def any?(saved) = saved['on'] != false && FLAGS.keys.excluding('overdue_handoff').any? { |k| saved[k] }

  def booking?(saved) = saved['booking'] && saved['booking_user_ids'].any?
end
