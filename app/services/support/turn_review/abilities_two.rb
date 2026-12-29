# Soporte · G1, paso 4 en el motor 2.0: lo que sabe hacer lo dicen sus habilidades prendidas (Motor2::Skills).
class Support::TurnReview::AbilitiesTwo < Support::TurnReview::Abilities
  ENGINE = 'two'.freeze

  private

  def config = @config ||= Support::TurnReview::SetupTwo.new(@turn).config

  def lacking(key, data)
    return files if key == 'files'
    return off(key, data) unless config.skill_on?(key)

    case key
    when 'appointments' then no_calendar unless calendar?
    when 'tickets' then no_case_type if case_types.none?
    end
  end

  def off(key, data)
    build("setup.off_#{key}", 'fail', "«#{name}» no tiene prendido #{data['label']}",
          action: 'Préndelo en «Qué hace». Si es un agente listo que no lo trae, usa uno que sí.', where: where)
  end

  # Como Motor2::Skills::Appointments#on?
  def calendar?
    settings = config.skill('appointments')
    return true if Booking::AgentSettings.link_only?(settings)

    users = Array(settings['user_ids']).map(&:to_i).select(&:positive?)
    users.any? ? calendars.exists?(user_id: users) : calendars.exists?(id: Array(@turn.template.calendar_integration_ids))
  end

  def case_types
    ids = Array(config.skill('tickets')['types']).filter_map { |type| type.to_h['case_type_id'] }
    @turn.account.case_types.where(id: ids)
  end

  def files
    return no_files if config.attachments.none?
    return if config.file_rules.any?

    build('setup.file_unused', 'fail', "«#{name}» tiene archivos, pero sin regla de cuándo mandarlos",
          action: 'Ponle a cada archivo cuándo se manda.', where: where)
  end

  def no_case_type
    build('setup.no_case_type', 'fail', "«#{name}» no tiene elegido qué tipo de caso levantar",
          action: 'Elige al menos un tipo de caso.', where: where)
  end
end
