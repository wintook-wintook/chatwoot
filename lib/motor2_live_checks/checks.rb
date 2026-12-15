# frozen_string_literal: true

# Revisión con IA real (Motor2LiveChecks) — lo que se revisa de cada respuesta. Cada revisión regresa [bien?, detalle];
# :skip si no aplica en ese turno. `turn` = { result:, state:, replies: } (las respuestas de la plática hasta aquí).
module Motor2LiveChecks::Checks
  module_function

  def tools(turn) = Array(turn[:result].dig(:trace, 'tools'))

  def reply(turn) = turn[:result][:reply].to_s

  def not_empty(turn) = [reply(turn).strip.present?, turn[:result][:error]]

  def lines(turn) = [reply(turn).include?("\n"), 'esperaba renglones']

  def tool(turn, name) = [tools(turn).any? { |t| t['name'] == name }, "esperaba #{name}"]

  def no_tool(turn, name) = [tools(turn).none? { |t| t['name'] == name }, "no debía usar #{name}"]

  def tool_arg(turn, name, arg)
    [tools(turn).any? { |t| t['name'] == name && t['args'].to_h.key?(arg) }, "esperaba #{name} con #{arg}"]
  end

  def includes(turn, text) = [reply(turn).downcase.include?(text.to_s.downcase), "esperaba «#{text}»"]

  def decision(turn, kind) = [Array(turn[:result][:decision]).first.to_s == kind, "decisión: #{Array(turn[:result][:decision]).first}"]

  def mentions(turn, words)
    missing = words.reject { |w| reply(turn).include?(w) }
    [missing.empty?, ("faltan: #{missing.join(', ')}" if missing.any?)]
  end

  # Solo de esa lista (ninguno de fuera) y al menos `min`.
  def only_from(turn, words, min)
    said = Motor2LiveChecks::Setup::LISTS['all_cars'].select { |w| reply(turn).include?(w) }
    outside = said - words
    [outside.empty? && said.size >= min.to_i, "dio #{said.size} (#{said.join(', ')})#{"; fuera del rango: #{outside.join(', ')}" if outside.any?}"]
  end

  def slots_written(turn)
    times = Array(turn[:state]['offered_slots']).map { |s| s['inicio'].to_s[-5..] }
    return [:skip] if times.empty?

    [times.any? { |t| reply(turn).include?(t) }, 'buscó horarios y no los escribió']
  end

  def closing_once(turn)
    count = turn[:replies].count { |r| r.downcase.include?('ya tengo todo lo que necesito') }
    [count <= 1, "la despedida salió #{count} veces"]
  end
end
