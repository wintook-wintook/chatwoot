# Soporte · primera respuesta de Dali (docs/dali_primera_respuesta_plan.md P6): la ficha 2.0 cambió después de esa respuesta, así que quizá
# ya está corregido. Es sospecha: sin IA no se sabe si lo que cambió es lo que contestó mal. Solo lee las versiones.
# De tipo «none»: no dice que hoy esté mal armado, y el investigador revisa las versiones por su cuenta (AgentTools#version_at).
#   texts: false  no enseña lo que dicen las instrucciones (a quien no entra a Agentes IA)
class Support::TurnReview::LaterChange
  SHOWN = 3
  LINE_MAX = 200
  PIECES = /(?<=[.;!?])\s+|\n+/

  def initialize(turn, texts:, zone:)
    @turn = turn
    @texts = texts
    @zone = zone
  end

  def call
    return [] if @turn.reply.nil? || @turn.engine != '2' || before.nil? || changed_at.nil?

    [Support::TurnReview.finding('none.changed_since', 'warn', "«#{@turn.template.name}» cambió después de esa respuesta (#{at(changed_at)})",
                                 detail: detail, where: Support::TurnReview.agent_where(@turn.template),
                                 action: 'Hazle la misma pregunta en una conversación nueva: si ya contesta bien, no cambies nada más. Si no, ' \
                                         'levanta un caso a soporte.')]
  end

  private

  def versions = @versions ||= Support::Investigator::SheetVersions.new(@turn.template, seen_row: ->(*) {})
  def before = @before ||= versions.on(@turn.reply.created_at)
  def at(time) = time.in_time_zone(@zone).strftime('%d/%m a las %H:%M')

  def changed_at
    @changed_at ||= versions.after(@turn.reply.created_at).last&.created_at if versions.read(before)[:cambio_hasta_hoy].any?
  end

  def detail
    old = pieces(before.snapshot.dig('motor2', 'instructions'))
    now = pieces(@turn.template.motor2.to_h['instructions'])
    said = [quote('Cuando contestó, sus instrucciones decían', old - now), quote('Ahora dicen', now - old)].compact
    return 'Contestó con lo que tenía ese día; puede que ya esté corregido.' if said.empty? || !@texts

    [*said, 'Si eso era lo que estaba mal, ya está corregido.'].join(' ')
  end

  def pieces(text) = text.to_s.split(PIECES).map(&:squish).compact_blank

  def quote(label, found)
    "#{label}: #{found.first(SHOWN).map { |piece| "«#{piece.truncate(LINE_MAX)}»" }.join(', ')}." if found.any?
  end
end
