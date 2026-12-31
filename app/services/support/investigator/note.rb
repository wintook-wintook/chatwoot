# Investigador de soporte · F7: el resultado como nota interna del caso. Solo la ve el equipo.
# Una evidencia que señala un renglón o un archivo que no se leyó en esta investigación se quita, y si no queda ninguna la seguridad baja.
class Support::Investigator::Note
  MAX = 6

  # place: solo si contesta en una plática (Support::Investigator::Place).
  def initialize(result, toolbox, agent_case: false, place: nil)
    @result = result
    @toolbox = toolbox
    @proofs = result['evidencia'].to_a.filter_map { |proof| read?(proof) ? proof : checked(proof) }
    @verdict = Support::Investigator::Verdict.new(result['veredicto'], toolbox: toolbox, proofs: @proofs, agent_case: agent_case,
                                                                       failures: result['fallas_al_repetir'],
                                                                       lost: place&.lost?(@proofs, result))
  end

  def verdict = @verdict.kind

  def confidence
    stated = @result['seguridad']
    (@proofs.empty? || @verdict.refused) && %w[alta media].include?(stated) ? 'baja' : stated
  end

  # ¿Cita algo que la consulta en vivo a un canal encontró mal?
  def live? = @proofs.any? { |proof| proof['revision'].to_s.start_with?('channel.') && @toolbox.problems_read.include?(proof['revision']) }
  # Los hallazgos de la revisión de Dali que cita y que están mal.
  def confirmed_codes = @proofs.pluck('revision').compact.uniq.select { |code| @toolbox.problems_read.include?(code) }
  def confirmed_texts = @toolbox.problem_texts.values_at(*confirmed_codes)
  delegate :old_version?, :refused, to: :@verdict

  def to_s
    [t('title'), verdict_line, "**#{t('cause')}** · #{t("confidence.#{confidence}")}\n#{@result['causa']}",
     "**#{t("next.#{next_step}")}**\n#{@result['que_hacer']}",
     section('evidence', @proofs.first(MAX).map { |proof| "#{proof['hallazgo']} #{source(proof)}" }),
     section('discarded', @result['descartado'].to_a.first(MAX)), draft, t('footer')].compact.join("\n\n")
  end

  # La línea nuestra que falla: la del error guardado que cita; si no, la que señaló como culpable; si no, la última que citó (la evidencia va
  # del síntoma a la causa). Solo vale una que sí leyó.
  def code_line
    line = error&.frames&.first.to_s[/\A\S+:\d+/]
    return line if line

    place = [@result['linea_que_falla'], *@proofs.reverse].compact.find { |each| read_line?(each) }
    place&.values_at('archivo', 'linea')&.join(':')
  end

  # El error guardado que cita como prueba.
  def error
    ids = @proofs.select { |proof| proof['tabla'] == Support::Investigator::AgentTools::ERRORS }.pluck('id')
    SupportInternalError.where(id: ids).order(:id).first
  end

  private

  def draft
    text = Support::Investigator::Draft.new(verdict, @result['para_el_cliente']).text
    text && "**#{t('draft')}**\n#{text}"
  end

  def verdict_line
    ["**#{t('verdict')}** · #{t("verdicts.#{verdict}")}", (t("refused.#{@verdict.refused}") if @verdict.refused),
     (t('old_version') if @verdict.old_version?), repeated].compact.join("\n")
  end

  def repeated = @verdict.repeated&.then { |how, data| t("repeated.#{how}", times: Support::Investigator::Repeat::TIMES, **data) }

  # «Pasarlo a desarrollo» solo si de verdad es del código o un límite.
  def next_step
    stated = @result['siguiente']
    stated == 'codigo' && %w[codigo limite].exclude?(verdict) ? 'confirmar' : stated
  end

  def t(key, **) = I18n.t("support.investigator.note.#{key}", **)
  def section(key, lines) = lines.any? ? "**#{t(key)}**\n#{lines.map { |line| "- #{line}" }.join("\n")}" : nil

  def read_line?(place) = @toolbox.lines_read.include?([place['archivo'], place['linea']])

  def read?(proof)
    (proof['tabla'].present? && proof['id'].present? && @toolbox.rows_read.include?([proof['tabla'], proof['id']])) ||
      (proof['archivo'].present? && @toolbox.files_read.include?(proof['archivo']))
  end

  # Lo que trajo una revisión de Dali. Sola: una tabla o un archivo que no se leyó no se cuela con ella.
  def checked(proof)
    proof.slice('hallazgo', 'revision') if proof['revision'].present? && @toolbox.codes_read.include?(proof['revision'])
  end

  def source(proof)
    return "(#{t('check', code: proof['revision'])})" if proof['revision'].present? && proof.values_at('tabla', 'archivo').none?(&:present?)

    return "(#{t('row', table: proof['tabla'], id: proof['id'])})" if proof['tabla'].present? && proof['id'].present?

    "(#{[proof['archivo'], proof['linea']].compact.join(':')})"
  end
end
