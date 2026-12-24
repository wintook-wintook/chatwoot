# Investigador de soporte · F7: el resultado como nota interna del caso. Solo la ve el equipo.
# Una evidencia que señala un renglón o un archivo que no se leyó en esta investigación se quita, y si no queda ninguna la seguridad baja.
class Support::Investigator::Note
  MAX = 6

  def initialize(result, toolbox)
    @result = result
    @toolbox = toolbox
    @proofs = result['evidencia'].to_a.select { |proof| read?(proof) }
  end

  def confidence
    stated = @result['seguridad']
    @proofs.empty? && %w[alta media].include?(stated) ? 'baja' : stated
  end

  def to_s
    [t('title'), "**#{t('cause')}** · #{t("confidence.#{confidence}")}\n#{@result['causa']}",
     "**#{t("next.#{@result['siguiente']}")}**\n#{@result['que_hacer']}",
     section('evidence', @proofs.first(MAX).map { |proof| "#{proof['hallazgo']} #{source(proof)}" }),
     section('discarded', @result['descartado'].to_a.first(MAX)), t('footer')].compact.join("\n\n")
  end

  private

  def t(key, **) = I18n.t("support.investigator.note.#{key}", **)
  def section(key, lines) = lines.any? ? "**#{t(key)}**\n#{lines.map { |line| "- #{line}" }.join("\n")}" : nil

  def read?(proof)
    (proof['tabla'].present? && proof['id'].present? && @toolbox.rows_read.include?([proof['tabla'], proof['id']])) ||
      (proof['archivo'].present? && @toolbox.files_read.include?(proof['archivo']))
  end

  def source(proof)
    return "(#{t('row', table: proof['tabla'], id: proof['id'])})" if proof['tabla'].present? && proof['id'].present?

    "(#{[proof['archivo'], proof['linea']].compact.join(':')})"
  end
end
