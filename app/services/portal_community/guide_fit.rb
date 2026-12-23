# Una guía larga dentro del tope de caracteres del chat de Dali, quedándose con lo que se pregunta.
#
# 23/12/2026: PortalCommunity::DaliGuides cortaba cada guía a sus primeros 3,000 caracteres y 73 de las 81 miden más:
# el modelo nunca veía cómo conectar un Gmail (carácter 3,967 de «Bandejas») ni el Diagnóstico de WhatsApp (11,441).
#
# La guía se parte por encabezados (##, ###) y las secciones largas, por renglones. Entra siempre el inicio; luego los
# bloques con las palabras de la pregunta (las que salen en pocos bloques valen más, y más si están en el encabezado) y,
# si sobra lugar, el resto en su orden. Salen en el orden original, con su encabezado y «[…]» donde se saltó algo.
# KnowledgeBase::SectionFit hace lo parecido con fichas separadas por renglones en blanco; las guías son listas largas
# bajo un encabezado y ahí quedarían como un solo bloque que no cabe.
module PortalCommunity::GuideFit
  GAP = '[…]'.freeze
  BLOCK = 900
  HEADING = /\A\#{2,4}\s/

  Block = Struct.new(:heading, :text, keyword_init: true) do
    def size = heading.to_s.size + text.size + GAP.size + 6
  end

  module_function

  def call(content, query, max)
    text = content.to_s
    return text if text.size <= max

    blocks = blocks_of(text)
    scores = scores_for(blocks, Assistant::Guides.words_of(query))
    return text.truncate(max) if scores.none?(&:positive?)

    render(blocks, choose(blocks, scores, max)).truncate(max)
  end

  def blocks_of(text)
    lines = text.lines.map(&:rstrip).reject(&:empty?)
    lines.slice_when { |_, line| line.match?(HEADING) }.flat_map do |section|
      heading = section.shift if section.first.match?(HEADING)
      chunks_of(section).map { |chunk| Block.new(heading: heading, text: chunk) }
    end
  end

  # Los renglones de una sección, juntos hasta BLOCK. Uno con sangría sigue al de arriba: no se separa de su paso.
  def chunks_of(lines)
    return [''] if lines.empty?

    lines.each_with_object([]) do |line, chunks|
      full = chunks.empty? || (!line.start_with?(' ') && chunks.last.size + line.size > BLOCK)
      full ? chunks << +line : chunks.last << "\n#{line}"
    end
  end

  def scores_for(blocks, words)
    stems = words.map { |word| Assistant::Guides.stem(Assistant::Guides.sound(word)) }.uniq
    points = blocks.map { |block| points_of(block, stems) }
    totals = stems.each_index.map { |s| [points.count { |row| row[s].positive? }, 1].max }
    points.map { |row| row.zip(totals).sum { |value, total| value / total } }
  end

  # Por palabra: 2 si está en el encabezado, 1 si está en el texto.
  def points_of(block, stems)
    heading = plain(block.heading)
    body = plain(block.text)
    stems.map do |stem|
      next 2.0 if heading.include?(stem)

      body.include?(stem) ? 1.0 : 0.0
    end
  end

  def plain(text) = Assistant::Guides.sound(Assistant::Guides.normalize(text))

  # Índices que entran, cada uno solo si cabe completo.
  def choose(blocks, scores, max)
    rest = (1...blocks.size).to_a
    matching, others = rest.partition { |i| scores[i].positive? }
    budget = max
    [0, *matching.sort_by { |i| [-scores[i], i] }, *others].each_with_object([]) do |i, chosen|
      next if blocks[i].size > budget

      chosen << i
      budget -= blocks[i].size
    end.sort
  end

  def render(blocks, chosen)
    previous = -1
    heading = nil
    parts = chosen.flat_map do |i|
      out = []
      out << GAP if i > previous + 1
      out << blocks[i].heading if blocks[i].heading && blocks[i].heading != heading
      heading = blocks[i].heading
      previous = i
      out << blocks[i].text
    end
    parts << GAP if previous < blocks.size - 1
    parts.reject(&:empty?).join("\n")
  end
end
