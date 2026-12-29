# Soporte · G1, paso 4: ¿ese agente sabe hacer lo que se le pide, y tiene lo que necesita? (config/support/agent_capabilities.yml)
# Solo se revisa aquello de lo que se quejó, o lo que el mensaje del cliente pide por sí solo (una nota de voz).
# Lo que necesita depende del motor: AbilitiesOne (su Entrenamiento) · AbilitiesTwo (su ficha).
class Support::TurnReview::Abilities
  CONFIG = YAML.safe_load(Rails.root.join('config/support/agent_capabilities.yml').read).freeze
  ALL = CONFIG['abilities'].transform_values { |data| data.merge('words' => /#{data['words']}/i) }.freeze

  def self.for(turn) = (turn.engine == '2' ? Support::TurnReview::AbilitiesTwo : Support::TurnReview::AbilitiesOne).new(turn)

  def initialize(turn)
    @turn = turn
  end

  def call = ALL.filter_map { |key, data| review(key, data) if asked?(data) }

  private

  def build(...) = Support::TurnReview.finding(...)
  def where = Support::TurnReview.agent_where(@turn.template)
  def name = @turn.template&.name || 'El agente'

  def asked?(data)
    return true if @turn.about.match?(data['words'])

    kind = data['attachment']
    kind.present? && @turn.incoming && @turn.incoming.content.blank? && @turn.incoming.attachments.any? { |file| file.file_type == kind }
  end

  def review(key, data)
    how = data[self.class::ENGINE]
    return if how['built_in']
    return lacking(key, data) unless how['limit']

    build("limit.#{key}", 'fail', "«#{name}» no sabe #{data['label']}",
          detail: how['limit'], action: 'Si lo necesitas, pídelo a soporte como mejora.')
  end

  def calendars = UserCalendarIntegration.where(account_id: @turn.account.id)

  def no_calendar
    build('setup.no_calendar', 'fail', "«#{name}» no tiene un calendario conectado para agendar",
          detail: 'Sin calendario no puede ver horarios ni apartar la cita.', action: 'Elige en el agente un calendario de Google conectado.',
          where: where)
  end

  def no_files
    build('setup.no_files', 'fail', "«#{name}» no tiene archivos para mandar", action: 'Súbelos en la pestaña «Archivos» del agente.', where: where)
  end
end
