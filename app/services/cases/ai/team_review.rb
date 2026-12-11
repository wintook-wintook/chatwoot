# frozen_string_literal: true

# Informes › Análisis de conversaciones › Comparar al equipo (2026-12-07): una sola lectura de Dali con las
# conversaciones de cada persona (las MAX_PEOPLE con más conversaciones en el período; la muestra se reparte entre
# ellas) y, por persona, su semáforo por punto del enfoque, su mayor fortaleza y lo que más debe mejorar. Los números
# salen de la base. Avisa antes cuántas va a leer (la pantalla): cuesta tokens.
class Cases::Ai::TeamReview < Cases::Ai::BaseService
  MAX_PEOPLE = 8
  PER = 4
  CHARS = 150

  def review(range:, limit:, focus:)
    focus = Cases::Ai::ReviewFocus.focus(focus)
    people = samples(range, limit)
    result = { 'mode' => 'compare', 'focus' => focus, 'sample_size' => people.values.sum(&:size), 'people' => [] }
    return result if people.empty?

    stats = Cases::Ai::ConversationStats.for(@account, people.keys.map(&:id), range)
    raw = chat(system: system_prompt(focus), user: user_prompt(people, stats), json: true, temperature: 0.2, max_tokens: 2500)
    raw.present? ? result.merge(clean(raw, focus, people, stats)) : nil
  end

  # Quiénes entran y cuántas de cada uno (para avisar antes): [[user, n], …]
  def plan(range:, limit:)
    counts = Cases::Ai::ConversationSample.scope(@account, range: range).where.not(assignee_id: nil)
                                          .group(:assignee_id).order(Arel.sql('COUNT(*) DESC')).limit(MAX_PEOPLE).count
    return [] if counts.empty?

    each = (limit.to_i / counts.size).clamp(3, 20)
    users = @account.users.where(id: counts.keys).index_by(&:id)
    counts.filter_map { |id, total| users[id] && [users[id], [each, total].min] }
  end

  private

  def read_timeout = 120

  def samples(range, limit)
    all = plan(range: range, limit: limit).to_h do |user, each|
      [user, Cases::Ai::ConversationSample.take(@account, limit: each, range: range, user_id: user.id)]
    end
    all.reject { |_user, sample| sample.empty? }
  end

  def system_prompt(focus)
    <<~PROMPT.strip
      Eres #{Cases::Ai::ReviewFocus.role(focus)}. Recibes conversaciones con clientes agrupadas por persona (P1, P2…).
      «C:» es el cliente y «A:» el negocio. Compara a las personas, con tono respetuoso. Para cada una califica cada punto con green (lo hace
      bien), yellow (a veces) o red (no lo hace), con el porqué en pocas palabras:
      #{Cases::Ai::ReviewFocus.criteria_text(focus)}
      y di su mayor fortaleza (strength) y lo que más debe mejorar (improve), cada una en una frase con una conversación
      de ejemplo (#). Además «team»: en una o dos frases, lo que más se repite en todo el equipo.
      Usa SOLO la muestra. Responde EXCLUSIVAMENTE con JSON:
      { "team": "…", "people": [{ "ref": "P1", "scores": [#{score_example(focus)}],
        "strength": "…", "strength_example": 101, "improve": "…", "improve_example": 87 }] }
    PROMPT
  end

  def score_example(focus)
    Cases::Ai::ReviewFocus::CRITERIA[focus].keys.map { |key| %({ "key": "#{key}", "level": "…", "why": "…" }) }.join(', ')
  end

  def user_prompt(people, stats)
    blocks = people.each_with_index.map do |(user, sample), index|
      lines = Cases::Ai::ConversationSample.lines(@account, sample, per: PER, chars: CHARS)
      "== P#{index + 1} · #{user.available_name} (#{sample.size} conversaciones) ==\n" \
        "#{Cases::Ai::SellerReview.stats_line(stats[user.id])}\n\n#{lines.join("\n\n")}"
    end
    blocks.join("\n\n")
  end

  def clean(raw, focus, people, stats)
    by_ref = Array(raw['people']).select { |row| row.is_a?(Hash) }.index_by { |row| row['ref'].to_s.upcase }
    rows = people.each_with_index.map do |(user, sample), index|
      person(user, sample, by_ref["P#{index + 1}"] || {}, focus).merge('stats' => stats[user.id])
    end
    { 'team' => raw['team'].to_s.strip.first(400), 'people' => rows }
  end

  def person(user, sample, row, focus)
    ids = sample.map(&:display_id)
    number = ->(value) { Cases::Ai::ConversationSample.number(value, ids) }
    { 'user' => { 'id' => user.id, 'name' => user.available_name }, 'sample_size' => sample.size,
      'scores' => Cases::Ai::ReviewFocus.scores(row['scores'], focus, ids),
      'strength' => row['strength'].to_s.strip, 'strength_example' => number.call(row['strength_example']),
      'improve' => row['improve'].to_s.strip, 'improve_example' => number.call(row['improve_example']) }
  end
end
