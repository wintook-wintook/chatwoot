# frozen_string_literal: true

# Motor 2.0 — revisión del turno con «Precio y ofertas paso a paso» (Motor2::Skills::OfferSteps): no adelanta ni anuncia una
# oferta y sí da la que toca. Se le pide una vez y, si no, lo corrige el código. Sin esa habilidad, no hace nada.
# Lo incluye Motor2::Runner; lo corre Motor2::QuestionGuard#guard_turn.
module Motor2::OfferGuard
  # «[envío imagen de la beca]», «(Adjunto imagen…)»: el modelo lo escribe en vez de mandarla.
  PLACEHOLDER = /[ \t]*[\[(][^\])\n]*\b(imagen|im[aá]genes|adjunt[oa]|flyer)\b[^\])\n]*[\])][ \t]*/i

  def self.without_placeholders(text) = text.gsub(PLACEHOLDER, ' ').gsub(/[ \t]+$/, '').gsub(/\n{3,}/, "\n\n").strip

  private

  # El código ya le dio la oferta que toca: no se le pide buscar (Motor2::ReplyChecks).
  def unsearched_question? = !find_skill('offer_steps')&.answered? && super

  def ensure_offer_steps(messages, text)
    steps = find_skill('offer_steps')
    problem = steps&.problem(text)
    return text unless problem

    @trace.event(:revision, 'precio y ofertas: no era lo que tocaba')
    messages << { role: 'assistant', content: text } << { role: 'system', content: "#{problem}\nReescribe tu mensaje." }
    again = clean(run(messages))
    again = text if again.blank? || unsourced?(again)
    steps.problem(again) ? steps.corrected(again) : again
  end
end
