# frozen_string_literal: true

# Informes › Análisis de conversaciones › una persona (2026-12-07): Dali lee las conversaciones de las que es
# responsable y la evalúa según el enfoque (Ventas por omisión): semáforo por punto, lo que hace bien, lo que debe
# mejorar con «lo que pudo decir», ventas que se le escapan y clientes molestos. Los números (atendidas, sin respuesta,
# primera respuesta, oportunidades) salen de la base, sin IA. Los ejemplos se filtran contra la muestra enviada.
class Cases::Ai::SellerReview < Cases::Ai::BaseService
  PER = 6
  CHARS = 180
  MAX_ITEMS = 3

  def review(user:, range:, limit:, focus:)
    focus = Cases::Ai::ReviewFocus.focus(focus)
    sample = Cases::Ai::ConversationSample.take(@account, limit: limit, range: range, user_id: user.id)
    result = { 'mode' => 'user', 'focus' => focus, 'user' => { 'id' => user.id, 'name' => user.available_name },
               'stats' => Cases::Ai::ConversationStats.for(@account, [user.id], range)[user.id], 'sample_size' => sample.size }
    return result if sample.empty?

    prompt = user_prompt(sample, user, result['stats'])
    raw = chat(system: system_prompt(focus, user), user: prompt, json: true, temperature: 0.2, max_tokens: 1800)
    raw.present? ? result.merge(clean(raw, focus, sample.map(&:display_id))) : nil
  end

  # 45 min · 3 horas · 10 días (como lo diría una persona).
  def self.duration(minutes)
    return 'sin dato' unless minutes
    return "#{minutes} min" if minutes < 60
    return "#{(minutes / 60.0).round} horas" if minutes < 1440

    "#{(minutes / 1440.0).round} días"
  end

  # Los números que ve Dali (también los usa Comparar al equipo).
  def self.stats_line(stats)
    stats = stats.to_h
    "NÚMEROS DEL PERÍODO (de la base, son ciertos): #{stats['handled']} conversaciones, #{stats['unanswered']} esperando su " \
      "respuesta, primera respuesta promedio #{duration(stats['first_reply_minutes'])}, #{stats['opportunities']} oportunidades " \
      "creadas, #{stats['won']} ganadas. Califica la rapidez y el seguimiento de acuerdo con estos números."
  end

  private

  def read_timeout = 90

  def system_prompt(focus, user)
    <<~PROMPT.strip
      Eres #{Cases::Ai::ReviewFocus.role(focus)}. Revisas las conversaciones con clientes de #{user.available_name}
      para ayudarle a mejorar. «C:» es el cliente y «A:» el negocio (puede incluir mensajes de un agente de IA: evalúa a
      la persona). Sé concreto, en español y en lenguaje sencillo; nada de teoría. Tono de entrenador: claro pero
      respetuoso: nunca uses «inaceptable», «pésimo», «terrible» ni «malo». En «scores» van SIEMPRE los 5 puntos, uno
      por cada clave (#{Cases::Ai::ReviewFocus::CRITERIA[focus].keys.join(', ')}); si no hay cómo verlo, yellow.
      Califica cada punto con green (lo hace bien), yellow (a veces) o red (no lo hace), con el porqué en una frase y una
      conversación de ejemplo (#):
      #{Cases::Ai::ReviewFocus.criteria_text(focus)}
      Además: summary (una frase de cómo va), strengths (máx. 3 cosas que hace bien), improve (máx. 3 cosas a mejorar,
      cada una con «better»: el mensaje exacto que pudo escribirle al cliente en esa conversación, en sus palabras y en
      una o dos frases, no un consejo), lost_sales (clientes que
      preguntaron precio, cotización o disponibilidad y tienen «oportunidad: no»; máx. 5) y upset (clientes molestos; máx. 5).
      Usa SOLO la muestra; los ejemplos son los # que recibiste. Responde EXCLUSIVAMENTE con JSON:
      { "summary": "…", "scores": [#{score_example(focus)}],
        "strengths": [{ "text": "…", "example": 101 }], "improve": [{ "text": "…", "example": 87, "better": "…" }],
        "lost_sales": [{ "conversation": 87, "why": "…" }], "upset": [{ "conversation": 55, "why": "…" }] }
    PROMPT
  end

  # Con sus números del período: la calificación de rapidez y seguimiento no puede contradecirlos.
  # Un renglón por cada punto del enfoque: así califica los cinco.
  def score_example(focus)
    Cases::Ai::ReviewFocus::CRITERIA[focus].keys.map { |key| %({ "key": "#{key}", "level": "…", "why": "…", "example": 101 }) }.join(', ')
  end

  def user_prompt(sample, user, stats)
    lines = Cases::Ai::ConversationSample.lines(@account, sample, per: PER, chars: CHARS)
    "#{self.class.stats_line(stats)}\n\nCONVERSACIONES DE #{user.available_name} (#{sample.size}):\n\n#{lines.join("\n\n")}"
  end

  def clean(raw, focus, ids)
    { 'summary' => raw['summary'].to_s.strip.first(300), 'scores' => Cases::Ai::ReviewFocus.scores(raw['scores'], focus, ids),
      'strengths' => notes(raw['strengths'], ids), 'improve' => notes(raw['improve'], ids, better: true),
      'lost_sales' => singles(raw['lost_sales'], ids), 'upset' => singles(raw['upset'], ids) }
  end

  def notes(list, ids, better: false)
    Array(list).filter_map do |item|
      next unless item.is_a?(Hash) && item['text'].present?

      row = { 'text' => item['text'].to_s.strip, 'example' => Cases::Ai::ConversationSample.number(item['example'], ids) }
      better ? row.merge('better' => item['better'].to_s.strip) : row
    end.first(MAX_ITEMS)
  end

  def singles(list, ids)
    rows = Array(list).filter_map do |item|
      next unless item.is_a?(Hash)

      id = Cases::Ai::ConversationSample.number(item['conversation'], ids)
      { 'conversation' => id, 'why' => item['why'].to_s.strip } if id
    end
    rows.uniq { |row| row['conversation'] }.first(5)
  end
end
