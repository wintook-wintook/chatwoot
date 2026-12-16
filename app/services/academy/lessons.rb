# frozen_string_literal: true

# Academia Kontrolya — el texto y los minutos de una lección (2026-12-16).
# Una lección es una guía de Dali completa o solo algunas de sus secciones (títulos ## o ###): así cada lección dura
# 3–10 minutos aunque la guía sea larga. Una sección ## trae sus ### hasta el siguiente ##.
#
#   Academy::Lessons.text(body, ['Para qué sirve', 'Crear una cotización']) → markdown de esas secciones
#   Academy::Lessons.minutes(step)  → minutos estimados (lectura ~160 palabras por minuto; ejercicio 5; configuración 3)
module Academy::Lessons
  WORDS_PER_MINUTE = 160
  EXERCISE_MINUTES = 5
  SETUP_MINUTES = 3

  module_function

  def text(body, sections)
    wanted = Array(sections).map { |s| normalize(s) }
    return body if wanted.empty?

    blocks(body).select { |b| wanted.include?(normalize(b[:title])) }.pluck(:text).join("\n\n")
  end

  def missing_sections(body, sections)
    have = blocks(body).map { |b| normalize(b[:title]) }
    Array(sections).reject { |s| have.include?(normalize(s)) }
  end

  # guides: { clave => guía } ya cargadas (Academy::Board las carga una vez por pantalla).
  def minutes(step, guides = nil)
    return step.minutes.to_i if step.minutes.present?
    return EXERCISE_MINUTES if step.exercise?
    return SETUP_MINUTES if step.setup?

    guide = guides ? guides[step.guide] : Assistant::Guides.all.find { |g| g.key == step.guide }
    return 5 unless guide

    words = text(guide.body, step.sections).split.size
    [(words.to_f / WORDS_PER_MINUTE).ceil, 2].max
  end

  # Cada título ## o ### con su texto (un ## incluye sus ###).
  def blocks(body)
    lines = body.to_s.lines
    lines.each_with_index.filter_map do |line, i|
      level = line[/\A(\#{2,3}) /, 1]&.size
      next unless level

      stop = lines[(i + 1)..].index { |l| (l[/\A(#+) /, 1]&.size || 9) <= level }
      { title: line.sub(/\A#+ /, '').strip, text: lines[i..(stop ? i + stop : -1)].join.strip }
    end
  end

  def normalize(text) = I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9 ]/, ' ').squish
end
