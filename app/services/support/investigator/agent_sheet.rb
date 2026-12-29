# Investigador de soporte · G2: cómo está armado un agente IA, y cómo estaba un día. Lo usa Support::Investigator::AgentTools.
class Support::Investigator::AgentSheet
  PAGE_CHARS = 7_000

  def initialize(account, seen_row:)
    @account = account
    @seen_row = seen_row
  end

  # conversation: la conversación (no su número), para leer lo que usó esa.
  def config(agent: nil, conversation: nil, from: 1)
    turn = conversation && Support::TurnReview::Turn.new(conversation)
    template = turn ? turn.template : @account.tracking_templates.find_by(id: agent)
    raise Support::Investigator::Denied, 'No encontré ese agente; da agent (su id) o conversation (el número que ve la persona).' unless template

    saw('tracking_templates', template.id)
    saw('contact_trackings', turn&.tracking&.id)
    two = Motor2.on?(template)
    { **basics(template), sabe_hacer: abilities(two), **(two ? { ficha: template.motor2 } : training(turn, template, from)) }
  end

  def version_at(agent:, at:, from: 1)
    template = @account.tracking_templates.find_by(id: agent) || raise(Support::Investigator::Denied, 'No encontré ese agente.')
    saw('tracking_templates', template.id)
    time = moment(at)
    sheets = Support::Investigator::SheetVersions.new(template, seen_row: @seen_row)
    return sheet_at(sheets, time) if Motor2.on?(template) && !sheets.before_two?(time)

    training_at(template, time, from)
  end

  private

  def sheet_at(sheets, time) = (version = sheets.on(time)) ? sheets.read(version) : sheets.none

  def training_at(template, time, from)
    version = version_on(template, time)
    return { aviso: 'No tiene versiones guardadas: no ha cambiado desde que se guardan, o se cambió por fuera.', **stamp(template) } unless version

    saw('tracking_template_versions', version.id)
    changes = TrackingTemplates::VersionDiff.between(version.snapshot, TrackingTemplateVersion.snapshot_of(template))
    { tabla: 'tracking_template_versions', id: version.id, motor: '1', version: version.version, guardada: version.created_at.utc.iso8601,
      cambio_despues: changes.pluck(:field), entrenamiento: page(version.snapshot['complementary_prompt'], from) }
  end

  def saw(table, id) = id && @seen_row.call(table, id)

  def basics(template)
    { tabla: 'tracking_templates', id: template.id, nombre: template.name, motor: Motor2.on?(template) ? '2' : '1', objetivo: template.objective,
      contexto: template.ai_context.to_s.truncate(1_500), zona: template.timezone, calendarios: template.calendar_integration_ids,
      archivos: AiAgentAttachment.where(tracking_template_id: template.id).pluck(:name), reglas_de_archivos: template.file_rules }
  end

  def abilities(two)
    Support::TurnReview::Abilities::ALL.values.to_h do |data|
      how = data[two ? 'two' : 'one']
      [data['label'], how['limit'] ? "NO SABE: #{how['limit']}" : "sí, con #{how.values.first}"]
    end
  end

  def training(turn, template, from)
    text = turn ? turn.prompt : template.complementary_prompt.to_s
    report = ContactTrackings::Assistant::ValidatorService.new(text, account: @account).call
    { es_copia_vieja: turn && text.strip != template.complementary_prompt.to_s.strip, entrenamiento: page(text, from),
      comprobador: (report[:blocking] + report[:degrading]).first(12).map { |item| item.slice(:code, :route, :line, :message) } }.compact
  end

  # Por partes, con el número de cada línea.
  def page(text, from)
    lines = text.to_s.lines(chomp: true).each.with_index(1).map { |line, number| "#{number}: #{line.first(PAGE_CHARS)}" }
    start = from.to_i.clamp(1, [lines.size, 1].max)
    part = fitting(lines.drop(start - 1))
    after = start + part.size
    { lineas_en_total: lines.size, texto: part.join("\n"), sigue_en: (after if after <= lines.size) }.compact
  end

  def fitting(lines)
    size = 0
    lines.take_while.with_index { |line, i| (size += line.length) <= PAGE_CHARS || i.zero? }
  end

  def moment(text) = Time.find_zone('UTC').parse(text.to_s) || raise(Support::Investigator::Denied, 'at va así: 2026-12-29 15:30 (UTC).')

  # «baseline» es cómo estaba antes del primer cambio que se guardó: vale para todo lo anterior.
  def version_on(template, time)
    versions = template.versions.order(:version)
    versions.where(created_at: ..time).last || versions.find_by(source: 'baseline')
  end

  def stamp(template) = { ultimo_cambio: template.updated_at.utc.iso8601 }
end
