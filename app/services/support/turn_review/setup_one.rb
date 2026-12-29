# Soporte · G1, paso 3 en el motor 1.0: ¿se puede leer lo que está escrito? El comprobador del Asistente
# (ContactTrackings::Assistant::ValidatorService, sin IA) sobre la copia que usa ese seguimiento.
# Solo es causa comprobada lo que está mal en la ruta de ese mensaje, o en la que nombró; lo demás es sospecha.
class Support::TurnReview::SetupOne
  LIMIT = 3
  # Un agente sin rutas es válido: consulta la fuente que diga su Entrenamiento.
  IGNORED = %i[no_routes].freeze
  ROUTING = %i[duplicate_route_description route_without_description].freeze
  CHANGED = /\bya\s+(?:lo\s+|la\s+)?(?:corre[gj]|cambi|actuali[cz]|modifi[cq]|arregl)|no\s+toma\s+(?:los\s+)?cambios|
             sigue\s+(?:igual|con\s+lo\s+de\s+antes)/xi

  def initialize(turn)
    @turn = turn
  end

  def call = [stale_copy, *broken, *routing].compact

  # El seguimiento contesta con la copia que guardó al empezar: lo que se corrija después no le llega.
  def stale_copy
    template = @turn.tracking&.tracking_template
    own = @turn.tracking&.raw_complementary_prompt.to_s.strip
    return if template.nil? || own.blank? || own == template.complementary_prompt.to_s.strip

    build('setup.stale_copy', @turn.about.match?(CHANGED) ? 'fail' : 'warn',
          "Esta conversación usa una versión anterior de «#{template.name}»",
          detail: 'El agente cambió después de que empezó a atenderla; esos cambios solo valen en las conversaciones nuevas.',
          action: 'Termina el seguimiento de esa conversación y asígnale otra vez el agente.', where: 'Agentes IA › Seguimientos')
  end

  private

  def build(...) = Support::TurnReview.finding(...)

  def report = @report ||= ContactTrackings::Assistant::ValidatorService.new(@turn.prompt, account: @turn.account).call

  def broken
    return [] if @turn.prompt.blank?

    found = report[:blocking].reject { |item| IGNORED.include?(item[:code]) }
    found.partition { |item| concerns?(item) }.flatten(1).first(LIMIT).map do |item|
      written(item, concerns?(item) ? 'fail' : 'warn')
    end
  end

  # Por qué pudo caer en otra ruta.
  def routing
    return [] if @turn.prompt.blank?

    report[:degrading].select { |item| ROUTING.include?(item[:code]) && concerns?(item) }.first(LIMIT).map { |item| written(item, 'warn') }
  end

  def written(item, status)
    build("setup.#{item[:code]}", status, 'Hay algo mal escrito en el Entrenamiento del agente',
          detail: item[:message].to_s.squish.truncate(400), action: 'Corrígelo en el Entrenamiento.',
          where: Support::TurnReview.agent_where(@turn.template))
  end

  def concerns?(item)
    names = [item[:route], *Array(item[:routes])].compact_blank.map(&:to_s)
    names.any? { |name| name == @turn.route&.name || named?(name) }
  end

  def named?(name)
    name.length >= 4 && @turn.about.match?(/(?<![[:alnum:]])#{Regexp.escape(name).gsub('_', '[_ ]')}(?![[:alnum:]])/i)
  end
end
