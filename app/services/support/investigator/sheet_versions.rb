# Investigador de soporte · V1 (docs/versiones_ficha_agentes_2_plan.md): cómo estaba la ficha de un agente 2.0 un día y qué cambió después.
# El 2.0 contesta con la ficha de hoy, no con una copia: qué versión usó un mensaje se sabe por la fecha.
#   on(time)            la versión de ese momento (Motor2Version), o nil
#   since(from, reply)  para agent_turn: la de ese mensaje y las que se guardaron después
#   read(version)       la ficha de esa versión, lo que cambió hasta hoy y en qué versión
class Support::Investigator::SheetVersions
  TABLE = 'motor2_versions'.freeze
  LATER_MAX = 8
  TEXT_MAX = 400

  def initialize(template, seen_row:)
    @template = template
    @seen_row = seen_row
  end

  def on(time) = versions.reverse.find { |version| version.created_at <= time }

  # Antes de pasarlo a 2.0 contestaba con su Entrenamiento.
  def before_two?(time) = versions.first&.source == 'convert' && time < versions.first.created_at

  def since(from, reply = nil)
    later = after(from)
    return if later.empty?

    { version_de_ese_mensaje: on(from)&.version, guardadas_despues: later.last(LATER_MAX).map { |version| stamp(version) },
      cambio_mientras_contestaba: (true if reply && later.first.created_at <= reply) }.compact
  end

  def after(time) = versions.select { |version| version.created_at > time }

  def read(version)
    @seen_row.call(TABLE, version.id)
    { tabla: TABLE, id: version.id, motor: '2', **stamp(version), cambio_hasta_hoy: changes(version.snapshot, today),
      guardadas_despues: later(version), aviso: unsaved, ficha: version.snapshot['motor2'], ajustes: version.snapshot.except('motor2') }.compact
  end

  def none
    first = versions.first
    text = first ? "Su primera versión es del #{first.created_at.utc.iso8601}: antes no se sabe cómo estaba." : 'No tiene versiones guardadas.'
    { aviso: text, ultimo_cambio: @template.updated_at.utc.iso8601 }
  end

  private

  def versions = @versions ||= Motor2Version.where(tracking_template_id: @template.id).order(:version).to_a
  def today = @today ||= Motor2::AgentJson.snapshot(@template).as_json
  def stamp(version) = { version: version.version, guardada: version.created_at.utc.iso8601(3), origen: version.source }

  # Cada guardado de después y qué tocó, para decir cuál lo descompuso o lo arregló.
  def later(version)
    following = versions.select { |each| each.version > version.version }
    pairs = [version, *following].each_cons(2).to_a.last(LATER_MAX)
    pairs.map do |before, after|
      @seen_row.call(TABLE, after.id)
      { id: after.id, **stamp(after), cambio: changes(before.snapshot, after.snapshot).pluck(:campo) }
    end.presence
  end

  # Hay cambios que hoy no dejan versión (plan, sección 2).
  def unsaved
    fields = changes(versions.last.snapshot, today).pluck(:campo)
    "Hoy tiene cambios que ninguna versión registró, sin fecha conocida: #{fields.join(', ')}." if fields.any?
  end

  def changes(before, after)
    old = flat(before)
    new = flat(after)
    (old.keys | new.keys).sort.reject { |key| old[key] == new[key] }
                         .map { |key| { campo: key, antes: short(old[key]), despues: short(new[key]) } }
  end

  # { 'motor2' => { 'answers' => { 'x' => 1 } } } → { 'motor2.answers.x' => 1 }. Lo vacío es igual a no tenerlo.
  def flat(value, path = nil)
    return { path => value } unless value.is_a?(Hash)

    value.each_with_object({}) { |(key, each), all| all.merge!(flat(each, [path, key].compact.join('.'))) if each.present? || each == false }
  end

  def short(value) = value.is_a?(String) || value.nil? ? value&.truncate(TEXT_MAX) : value.to_json.truncate(TEXT_MAX)
end
