# frozen_string_literal: true

# Motor 2.0 — una respuesta predefinida que trae el precio y sus ofertas en renglones («Precio normal: $3,221», «Primera
# beca: …», «Segunda beca: …»), leída por pasos. Dice qué se puede enseñar y qué todavía no (Motor2::Skills::OfferSteps).
# Reconoce los renglones igual que el 1.0 (KnowledgeBase::StagedOffers), que no se toca.
#
#   sheet = Motor2::OfferSheet.new('Licenciatura en Derecho', contenido, ['Precio normal', 'Primera beca', 'Segunda beca'])
#   sheet.visible(1)              → la ficha sin las becas
#   sheet.steps[1]                → { label: 'Primera beca', text: 'Primera beca: 38%…', file: 'debeca1mat' }
#   sheet.reveals?('… $1,540', 2) → true: dice algo de un paso que todavía no toca
class Motor2::OfferSheet
  TOKEN = /\{\{\s*([\w-]+)\s*\}\}/
  AMOUNT = /\$\s?\d[\d,.]*|\d[\d,.]*\s?(?:pesos|mxn)\b|\d[\d.]*\s?%/i
  LINK_LINE = /\b(ligas?|links?|enlaces?|inscri\w*|compr\w*|apart\w*|reserv\w*|registr\w*)\b/i
  MAX_LABELS = 8
  MIN_STEPS = 2

  attr_reader :title, :steps

  # «Precio normal, Primera beca, Segunda beca» (con comas o en renglones) → los rótulos, en orden.
  def self.labels(text) = text.to_s.split(/[,;\n]+/).map(&:squish).compact_blank.uniq.first(MAX_LABELS)

  def self.amounts(text) = text.to_s.scan(AMOUNT).to_set { |a| amount_key(a) }

  # «$ 1,990.00» y «$1,990» son lo mismo; «38%» no es «$38».
  def self.amount_key(text)
    number = text[/\d[\d,.]*/].to_s.sub(/[.,]+\z/, '').sub(/\.0{1,2}\z/, '').delete(',')
    text.include?('%') ? "#{number}%" : number
  end

  def initialize(title, content, labels)
    @title = title.to_s
    @lines = content.to_s.lines
    @wanted = labels.map { |l| KnowledgeBase::StagedOffers.label(l) }
    @labels = labels
    @owner = owners
    @steps = build_steps
  end

  # Es una ficha con pasos (al menos el precio y una oferta).
  def valid? = steps.size >= MIN_STEPS

  # La ficha hasta el paso `count` (el precio siempre se ve), sin los marcadores de imagen.
  def visible(count)
    count = count.clamp(1, steps.size)
    kept = @lines.each_with_index.reject { |line, i| hidden_line?(line, @owner[i], count) }.map(&:first)
    clean(kept.join)
  end

  # ¿El texto da el paso `number` (1 = el precio)? Por su monto; si el paso no trae montos, por su rótulo.
  def said?(number, text)
    amount = steps[number - 1][:text][/\$\s?\d[\d,.]*/] || steps[number - 1][:text][AMOUNT]
    return self.class.amounts(text).include?(self.class.amount_key(amount)) if amount

    KnowledgeBase::StagedOffers.label(text).include?(KnowledgeBase::StagedOffers.label(steps[number - 1][:label]))
  end

  # ¿Da un monto o nombra una oferta de un paso que todavía no toca?
  def reveals?(text, count, allowed: Set.new)
    later = steps.drop(count)
    return false if later.empty?

    secret = later.map { |s| self.class.amounts(s[:text]) }.reduce(:|) - self.class.amounts(visible(count)) - allowed
    plain = KnowledgeBase::StagedOffers.label(text)
    self.class.amounts(text).intersect?(secret) || later.any? { |s| plain.include?(KnowledgeBase::StagedOffers.label(s[:label])) }
  end

  # Lo que tienen en común los rótulos de las ofertas («beca»): con solo el precio dado, no se menciona.
  def offer_words
    @offer_words ||= begin
      base, *offers = steps.map { |s| KnowledgeBase::StagedOffers.label(s[:label]).split.select { |w| w.size >= 4 } }
      offers.reduce(:&).to_a - base.to_a
    end
  end

  def offer_word_re = (/\b(#{offer_words.map { |w| Regexp.escape(w) }.join('|')})(s|es)?\b/i if offer_words.any?)

  # La liga para avanzar (inscribirse, comprar, apartar), si la ficha la trae.
  def link = link_line && link_line[KnowledgeBase::LinkGuard::URL_RE]

  # Con su rótulo: «Liga para inscribirse: https://…».
  def link_line
    @link_line ||= @lines.find { |line| line.match?(LINK_LINE) && line.match?(KnowledgeBase::LinkGuard::URL_RE) }
                         &.sub(/\A[ \t]*[-*•·][ \t]*/, '')&.strip&.sub(/[.,;)>]+\z/, '')
  end

  private

  # De qué paso es cada renglón (con los que le siguen, p. ej. su imagen), o nil.
  def owners
    current = nil
    @lines.map do |line|
      label = KnowledgeBase::StagedOffers.line_label(line)
      index = label && @wanted.index { |w| label == w || label.start_with?("#{w} ") }
      if index
        current = index
      elsif KnowledgeBase::StagedOffers.starts_new_block?(line)
        current = nil
      end
      current
    end
  end

  def build_steps
    @wanted.each_index.filter_map do |index|
      text = @lines.each_with_index.select { |_line, i| @owner[i] == index }.map(&:first).join
      next if text.blank?

      { index: index, label: @labels[index], text: clean(text).sub(/\A[ \t]*[-*•·][ \t]*/, '').strip, file: text[TOKEN, 1] }
    end
  end

  # Los pasos que faltan y, mientras falten, los renglones que hablan de esas ofertas («Última beca: NO HAY»).
  def hidden_line?(line, owner, count)
    return steps.index { |s| s[:index] == owner }.to_i >= count if owner
    return false if count >= steps.size || offer_words.empty?

    KnowledgeBase::StagedOffers.line_label(line).to_s.split.intersect?(offer_words)
  end

  def clean(text) = text.gsub(/^[ \t]*#{TOKEN.source}[ \t]*\n?/, '').gsub(TOKEN, '')
end
