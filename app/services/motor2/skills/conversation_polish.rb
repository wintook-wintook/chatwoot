# frozen_string_literal: true

# Motor 2.0 › «Plática» — lo que el código asegura en el mensaje antes de soltarlo (Motor2::Skills::Conversation#polish):
#   - no vuelve a saludar si ya saludó («Hola, gracias por escribir…» → «Gracias por escribir…»);
#   - no repite la lista de horarios ni la liga que ya dio en la plática (salvo que el cliente los pida): queda
#     «¿Te aparto alguno de los horarios que te pasé?»;
#   - de lo que viene de sus fuentes no da juicios que la ficha no dice («buen kilometraje», «excelente estado»).
module Motor2::Skills::ConversationPolish
  # Con su nombre después de la coma, se va completo («¡Hola, Laura! Estamos…» dejaba «Laura! Estamos…»).
  GREETING = /\A\s*¡?\s*(hola|buen[oa]s?\s+(d[ií]as|tardes|noches)|qu[eé]\s+tal)\b[^,.!?\n]{0,25}
              (,\s*(?-i:\p{Lu}\p{Ll}+(\s\p{Lu}\p{Ll}+)?)!|[,.!])\s*/xi
  JUDGMENT = /(?:,|\s+y\b)?\s*(?:(?:con\s+|en\s+|de\s+)?(?:muy\s+)?(?:buen[oa]?|excelente|bajo|poco|gran)\s+
              (?:kilometraje|estado|precio|rendimiento|ubicaci[oó]n|uso|versi[oó]n)|
              (?:y\s+)?como\s+nuev[oa]|(?:y\s+)?ideal\s+(?:para|si)\s+[^.,;\n?]*)/xi
  # «…, buena opción para uso diario» (solo como agregado después de coma: «es una buena opción» se queda).
  JUDGMENT_TAIL = /,\s*(?:una\s+)?buena\s+opci[oó]n(?:\s+para\s+[^.,;\n?]*)?/i
  BACK_TO_SLOTS = '¿Te aparto alguno de los horarios que te pasé?'

  private

  def without_greeting(text)
    return text unless greeted? && text.match?(GREETING)

    rest = text.sub(GREETING, '')
    rest.present? ? rest.sub(/\A[[:lower:]]/, &:upcase) : text
  end

  # Quita los renglones con horarios que ya dio (y el renglón que los presentaba) y la liga repetida.
  def without_repeats(text)
    return text unless repeat_slots? || repeat_link?

    lines = text.split("\n")
    kept = lines.filter_map { |line| without_repeated(line) }
    return text if kept == lines

    trace.event(:platica, 'no repitió los horarios o la liga que ya dio')
    rest = drop_orphan_intros(kept).join("\n").strip.sub(/\A([¿¡]?)([[:lower:]])/) { "#{Regexp.last_match(1)}#{Regexp.last_match(2).upcase}" }
    back_to_slots(rest, repeat_slots? && @turn.decision.nil?)
  end

  # Un renglón de lista con lo repetido se va completo; en un párrafo solo se van las oraciones que lo traen (la
  # respuesta a lo que preguntó se queda).
  def without_repeated(line)
    return line unless repeated_line?(line)
    return nil if line.lstrip.start_with?('•', '-', '*')

    rest = line.split(/(?<=[.!?])\s+/).reject { |sentence| repeated_line?(sentence) }.join(' ')
    rest.presence
  end

  def repeat_slots? = slots_ever_shown? && !asks_cita?

  def repeat_link? = link_ever_sent? && !asks_link? && !asks_cita?

  def repeated_line?(line)
    return true if repeat_slots? && slot_labels.any? { |label| line.include?(label) }

    repeat_link? && line.include?(booking_url)
  end

  # «Para verlo, te ofrezco estos horarios:» sin su lista ya no va.
  def drop_orphan_intros(lines)
    lines.each_with_index.reject do |line, i|
      line.strip.end_with?(':') && !lines[(i + 1)..].to_a.reject(&:blank?).first.to_s.lstrip.start_with?('•', '-', '*')
    end.map(&:first)
  end

  def back_to_slots(text, slots)
    return text if !slots || text.include?('?')

    [text, BACK_TO_SLOTS].compact_blank.join("\n\n")
  end

  # Juicios sobre lo que salió de sus fuentes (unidades, productos) que la ficha no dice.
  def without_judgments(text)
    return text if @turn.evidence.empty? && Array(state['unidades']).empty?
    return text unless [JUDGMENT, JUDGMENT_TAIL].any? { |pattern| text.match?(pattern) }

    seen = @turn.evidence.join(' ').downcase
    trace.event(:platica, 'quitó un juicio que la ficha no dice')
    [JUDGMENT, JUDGMENT_TAIL].reduce(text) do |out, pattern|
      out.gsub(pattern) { |phrase| seen.include?(phrase.strip.sub(/\A[,y]\s*/, '').downcase) ? phrase : '' }
    end
  end
end
