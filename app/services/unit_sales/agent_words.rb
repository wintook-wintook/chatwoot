# frozen_string_literal: true

# Venta de unidades — leer lo que pidió el cliente (UnitSales::AgentSearch): los tipos, los valores por sus «también le dicen»,
# las palabras sueltas, las faltas de dedo que se entienden y lo que no hay en el inventario. Todo sale de lo que declaró
# cada empresa en sus tipos y de su inventario. Usa @account y @types.
module UnitSales::AgentWords
  # Palabras que no dicen qué unidad busca.
  STOP = %w[de del la las el los lo un una uno unos unas y o con sin en que para por a al me mi mis tu tus su sus se
            tienen tienes tiene hay algo alguna alguno algun busco buscando quiero quisiera ocupo necesito interesa
            precio precios color colores modelo marca ano anio tipo mas menos barato barata caro cara nuevo nueva
            inventario catalogo lista listado todo todos toda todas completo completa opcion opciones unidad
            unidades modelos marcas disponible disponibles venta vendes venden informes info favor gracias hola buenas buenos dias tardes].freeze

  private

  # Lo que dijo, en: tipos, valores por sinónimo («troca» → Pick up), palabras sueltas y las que no existen en el inventario.
  def parse(words, type)
    text = " #{self.class.plain(words)} "
    values = []
    # Los valores se leen de lo que dijo completo: «casas» es el tipo «Propiedad» y también su valor «Casa».
    left = @types.flat_map(&:fields).reduce(text) { |current, field| take_values(current, field, values) }
    chosen = types_named(text, type)
    tokens = tokens_of(without_types(left))
    unknown = tokens.reject { |w| anywhere?(w) }
    query = { types: chosen, values: values.uniq, tokens: tokens, unknown: unknown, corrected: {} }
    unknown.dup.each { |word| fix_typo(query, word) }
    query.merge(gone: (query[:tokens] - query[:unknown]).reject { |w| anywhere?(w, InventoryUnit.available) })
  end

  # «picups» → el valor «pick up» (por su «pickup»); «toyta» → la palabra «toyota» del inventario.
  def fix_typo(query, word)
    meant = UnitSales::Words.closest(word, title_words.index_with(&:itself).merge(declared_words))
    return unless meant

    query[:unknown] -= [word]
    query[:tokens] -= [word]
    query[:corrected][word] = apply_meant(query, meant)
  end

  # Lo pone donde va (tipo, valor o palabra) y regresa cómo se dice.
  def apply_meant(query, meant)
    case meant
    when UnitType then query[:types] |= [meant]
    when Hash then query[:values] |= [meant[:value]]
    else query[:tokens] |= [meant]
    end
    return meant.plural_name if meant.is_a?(UnitType)

    meant.is_a?(Hash) ? meant[:value] : meant
  end

  # { 'pickup' => { value: 'pick up' }, 'terreno' => UnitType }: lo que la empresa declaró, junto y sin espacios.
  def declared_words
    @declared_words ||= begin
      types = @types.flat_map { |t| t.names.map { |n| [self.class.plain(n).delete(' '), t] } }
      values = @types.flat_map(&:fields).flat_map { |f| value_words(f).map { |value, word| [word.delete(' '), { value: value }] } }
      (types + values).to_h
    end
  end

  def title_words
    @title_words ||= InventoryUnit.where(account_id: @account.id, unit_type_id: @types.map(&:id)).distinct
                                  .pluck(Arel.sql("regexp_split_to_table(translate(lower(title), 'áéíóúüñ', 'aeiouun'), '[^a-z0-9]+')"))
  end

  def tokens_of(text) = text.split.reject { |w| STOP.include?(w) || w.size < 2 }.uniq.map { |w| singular(w) }

  # «grises» → «gris», «sedanes» → «sedan»: solo si la palabra tal cual no está en el inventario y sin la s sí (el
  # plural general rompía cosas en el 1.0: «unos» con el modelo «Uno»).
  def singular(word)
    return word if word.size < 4 || anywhere?(word)

    [word.delete_suffix('es'), word.delete_suffix('s')].uniq.find { |stem| stem != word && stem.size >= 3 && anywhere?(stem) } || word
  end

  # El tipo por nombre, plural o «también le dicen» ; sin nombrar ninguno, todos.
  def types_named(text, type)
    wanted = self.class.plain(type)
    @types.select do |unit_type|
      names = unit_type.names.map { |n| self.class.plain(n) }
      names.include?(wanted) || names.compact_blank.any? { |n| text.match?(UnitSales::Words.pattern(n)) }
    end
  end

  def without_types(text)
    names = @types.flat_map(&:names).map { |n| self.class.plain(n) }.compact_blank
    names.reduce(text) { |current, name| current.sub(UnitSales::Words.pattern(name), ' ') }
  end

  # Un valor de lista nombrado tal cual o por su sinónimo: «pick up», «troca» → «pick up».
  def take_values(text, field, values)
    value_words(field).each do |value, word|
      said = UnitSales::Words.pattern(word)
      next unless text.match?(said)

      text = text.sub(said, ' ')
      values << value
    end
    text
  end

  # [[valor, palabra]] de un campo: sus opciones y sus «también le dicen», las más largas primero.
  def value_words(field)
    pairs = field['options'].to_a.map { |o| [o, o] } + field['aliases'].to_h.flat_map { |value, words| Array(words).map { |w| [value, w] } }
    pairs.map { |value, word| [self.class.plain(value), self.class.plain(word)] }.reject { |_, w| w.blank? }.sort_by { |_, w| -w.size }
  end
end
