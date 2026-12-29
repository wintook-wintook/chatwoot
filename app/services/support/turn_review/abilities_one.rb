# Soporte · G1, paso 4 en el motor 1.0: lo que sabe hacer lo dice su Entrenamiento (las directivas).
class Support::TurnReview::AbilitiesOne < Support::TurnReview::Abilities
  ENGINE = 'one'.freeze
  FILE_RE = ContactTrackings::AgentAttachments::DIRECTIVE
  # @solicitudes también guarda cada servicio como un caso.
  TOLD_BY = { 'appointments' => /@agendar_calendar\b/i, 'tickets' => /@(?:crear_ticket|solicitudes)\b/i,
              'handoff' => ContactTrackings::AdvisorHandoff::DIRECTIVE_RE, 'erp' => ExternalDb::ConsultaDirectiveRenderer::DIRECTIVE }.freeze

  private

  def lacking(key, data)
    return files if key == 'files'
    return not_told(key, data) unless @turn.prompt.match?(TOLD_BY.fetch(key))

    appointments if key == 'appointments'
  end

  def not_told(key, data)
    build("setup.no_#{key}", 'fail', "«#{name}» no tiene la instrucción para #{data['label']}",
          detail: 'Aunque lo prometa en la plática, no lo hace.', action: 'Agrégala a la ruta que corresponde en el Entrenamiento.', where: where)
  end

  # Como ContactTrackingResponseAnalyzerJob#calendar_configured? y #appointment_allowed_for?
  def appointments
    return no_calendar unless calendars.exists?(id: calendar_ids)

    route = @turn.route
    return if route.nil? || route.escalation.blank? || route.escalation.match?(TOLD_BY['appointments'])

    build('setup.route_without_appointments', 'fail', "Ese mensaje cayó en la ruta «#{route.name}», que no agenda",
          detail: 'Esa ruta hace otra cosa si no resuelve, y ahí el agente no ofrece horarios.',
          action: 'Ajusta las descripciones de las rutas, o agrega la agenda a esa ruta.', where: where)
  end

  def calendar_ids = Array(@turn.template&.calendar_integration_ids.presence || @turn.tracking&.calendar_integration_ids)

  def files
    names = AiAgentAttachment.where(tracking_template_id: @turn.template.id).pluck(:name).map(&:downcase)
    return no_files if names.empty?

    asked = @turn.prompt.scan(FILE_RE).flatten.uniq
    lost = asked.reject { |each| names.include?(each.downcase) }
    return file_lost(lost) if lost.any?

    file_unused if asked.empty? && !sent_otherwise?
  end

  # Por su regla en «Archivos», o porque el nombre viene en la fuente de una ruta.
  def sent_otherwise? = @turn.template.file_rules.present? || @turn.routes.any?(&:source?)

  def file_unused
    build('setup.file_unused', 'fail', "«#{name}» tiene archivos, pero nada le dice cuándo mandarlos",
          action: 'Escribe en el Entrenamiento cuándo mandar cada archivo, o ponle su regla en «Archivos».', where: where)
  end

  def file_lost(names)
    build('setup.file_missing', 'fail', "El Entrenamiento pide archivos que el agente no tiene: #{names.first(5).join(', ')}",
          detail: 'El nombre debe ser igual al del archivo subido.', action: 'Sube el archivo con ese nombre o corrige el nombre.', where: where)
  end
end
