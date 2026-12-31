# frozen_string_literal: true

# «Precio y ofertas paso a paso» — de cuál ficha se habla y su liga (lo incluye Motor2::Skills::OfferSteps; usa #all_sheets, #state, @said,
# @named, @granted y #looked_up).
module Motor2::Skills::OfferSubjects
  SMALL = %w[de del la las el los en y o a para con por].freeze

  private

  # Una por opción: «Licenciatura en Derecho» y «Licenciatura en Derecho — Costos y becas» son la misma y llevan UNA cuenta
  # (manda la de título más corto; de la otra también se esconde lo que no toca).
  def sheets = @sheets ||= all_sheets.select { |title, _| main_title(title) == title }

  def main_title(title) = main_titles[KnowledgeBase::Selection.key(KnowledgeBase::Selection.subject_of(title))]

  def main_titles
    @main_titles ||= all_sheets.keys.group_by { |t| KnowledgeBase::Selection.key(KnowledgeBase::Selection.subject_of(t)) }
                               .transform_values { |titles| titles.min_by(&:size) }
  end

  # Las fichas que nombra el texto: la que más palabras suyas trae. Con empate («Administración»), solo si una está
  # completa; si no, varias (no se adivina).
  def named_in(text)
    said = words(text)
    scores = title_words.transform_values { |own| (own & said).sum { |w| 1.0 / word_count[w] } }.select { |_, score| score.positive? }
    best = scores.select { |_, score| (scores.values.max - score).abs < 0.0001 }.keys
    full = best.select { |title| (title_words[title] - said).empty? }
    full.one? ? full : best
  end

  def title_words = @title_words ||= sheets.keys.index_with { |t| words(KnowledgeBase::Selection.subject_of(t)).uniq - SMALL }

  def word_count = @word_count ||= title_words.values.flatten.tally

  def words(text) = KnowledgeBase::Selection.key(text).split

  # Las fichas de este turno: la que toca, las que buscó, la que nombró el cliente (o la de ahora) y las que nombra la respuesta.
  def in_play(text)
    named = named_in(text)
    titles = [@granted&.dig(:title), *@named, *looked_up, *(named if named.one?)]
    titles << state['offer_now'] if titles.compact.empty?
    titles.compact.uniq.select { |t| sheets[t] }
  end

  # Pidió la liga o cómo inscribirse y el mensaje quedó sin ella (no la puso o inventó una y se quitó): va la de su ficha.
  ASKS_LINK = /\b(liga|link|enlace)\b|\b(quiero|quisiera|d[oó]nde|c[oó]mo)\s+(\p{L}+\s+){0,2}(inscrib|registr|compr|apart)/i

  def with_asked_link(text)
    url = sheets[state['offer_now']]&.link_line if @said.match?(ASKS_LINK)
    return text if url.blank? || text.blank? || text.match?(KnowledgeBase::LinkGuard::URL_RE)

    lines = text.split("\n")
    at = lines.index { |line| line.rstrip.end_with?(':') }
    return lines.insert(at + 1, url[KnowledgeBase::LinkGuard::URL_RE]).join("\n") if at

    question = text[/\s*¿[^¿?]*\?\s*\z/].to_s
    [text.delete_suffix(question), url, question.strip].compact_blank.join("\n\n")
  end
end
