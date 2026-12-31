# frozen_string_literal: true

# «Precio y ofertas paso a paso» — ya se sabe de cuál opción se habla: lo que la búsqueda trae de otra («costo de titulación» trajo
# el de una maestría) no se le enseña al modelo, ni va su liga. Lo incluye Motor2::Skills::OfferSteps; lo usan
# Motor2::Skills::Knowledge y Motor2::ProspectPolish.
module Motor2::Skills::OfferSource
  # Pregunta por otras o por todas: ahí sí hacen falta las demás.
  COMPARES = /\b(todas|todos|otras|otros|cu[aá]les|compar\p{L}*|diferencia\p{L}*|cu[aá]l\s+(es|carrera|sale))\b/i

  # Lo encontrado, sin lo de otras opciones. Si no trajo nada de la de ahora, se busca otra vez con su nombre (el bloque).
  def own_results(question, found)
    return found if @options || titles_in(found).none? { |t| other_option?(t) } || compares?(question)

    found = again_with_name(found) { yield("#{question} #{state['offer_now']}") }
    found.map { |source| source.merge(resultados: Array(source[:resultados]).reject { |row| other_option?(row[:codigo]) }) }
  end

  # ¿Es de otra opción que la que se habla?
  def other_option?(title) = state['offer_now'].present? && option_of(title).present? && !this_option?(title)

  private

  def again_with_name(found)
    return found if this_there?(found)

    again = yield
    this_there?(again) ? again : found
  end

  def this_there?(found) = titles_in(found).any? { |title| this_option?(title) }

  def titles_in(found) = found.flat_map { |source| Array(source[:resultados]).pluck(:codigo) }

  def this_option?(title) = option_of(title) == state['offer_now']

  # De cuál opción es una predefinida («Licenciatura en Derecho — Plan de estudios»), o nil.
  def option_of(title) = main_titles[KnowledgeBase::Selection.key(KnowledgeBase::Selection.subject_of(title))]

  def compares?(question)
    @said.match?(COMPARES) || [named_in(question), named_in(@said)].any? { |named| named.one? && named != [state['offer_now']] }
  end
end
