# frozen_string_literal: true

# Motor 2.0 — «Precio y ofertas paso a paso»: qué quiso decir el cliente en su último mensaje. Con listas de palabras no
# alcanza («¿es la misma beca para administración?», «ando corto de dinero», «ah, entonces sí hay»); esta revisión corta y aparte
# (AiModels::REVIEW, temperatura 0) sí lo entiende. Solo interpreta: qué se da y cuándo lo decide Motor2::Skills::OfferSteps.
#
#   Motor2::OfferReader.new(account: a).call(options: ['Licenciatura en Derecho', …], history: […])
#   → { option: 'Licenciatura en Derecho' | nil, words: 'leyes' | nil, wants: :less | :offer | nil }
#     words = con qué palabras de su mensaje la nombró (sin eso y sin haberla platicado, es adivinar)
#     less = dice que es caro o quiere pagar menos · offer = pregunta por las ofertas (becas, descuentos)
# Si OpenAI falla: nil (OfferSteps sigue con sus palabras).
class Motor2::OfferReader < Cases::Ai::BaseService
  HISTORY = 10
  WANTS = { 'menos' => :less, 'oferta' => :offer }.freeze

  SYSTEM = <<~TEXT
    Lees una plática de ventas y dices qué quiso decir el CLIENTE en su ÚLTIMO mensaje (lo demás es contexto).
    "opcion": de cuál OPCIÓN de la lista habla, con su nombre exacto. Si compara dos, aquella para la que pregunta. Si no
      nombra ninguna («ahí», «esa», «¿y cuánto dura?»), la última de la que se venía hablando. Si no se sabe, null: no adivines.
    "palabras": las palabras de su último mensaje con las que la nombra, copiadas tal cual («leyes»), o null si no la nombra.
    "pide":
      "menos"  = dice que el precio de esa opción es alto, que no le alcanza o no tiene ese dinero, o quiere pagar menos u otra
                 oferta mejor que la que ya le dieron.
      "oferta" = pregunta si hay o cuáles son las becas, descuentos o promociones, o si la de otra opción también aplica a esta.
      "no"     = todo lo demás: agradece, se despide, solo confirma lo que le acaban de decir («ah, entonces sí hay»), pide
                 informes o el precio, pregunta cuánto dura, cómo se usa o qué pide la oferta que ya le dieron, dice que no es
                 caro, o habla del costo de otra cosa (un trámite, el título) o de otra persona.
    Escriben con faltas de ortografía: entiende la intención. Responde solo JSON: {"opcion": "…" | null, "palabras": "…" | null, "pide": "menos" | "oferta" | "no"}
  TEXT

  def call(options:, history:)
    result = chat(system: SYSTEM, user: context(options, history), json: true, temperature: 0, max_tokens: 100)
    return unless result.is_a?(Hash) && result.key?('pide')

    { option: options.find { |o| o.casecmp?(result['opcion'].to_s.strip) }, words: result['palabras'].to_s.squish.presence,
      wants: WANTS[result['pide']] }
  rescue StandardError => e
    Support::InternalErrors.record(e, source: 'agent_2', level: 'warning')
    Rails.logger.warn("[Motor2::OfferReader] #{e.class}: #{e.message}")
    nil
  end

  private

  def model = AiModels::REVIEW

  def context(options, history)
    lines = Array(history).last(HISTORY).map { |m| "#{m[:role].to_s == 'user' ? 'CLIENTE' : 'AGENTE'}: #{m[:content].to_s.squish.first(400)}" }
    "OPCIONES:\n#{options.join("\n")}\n\nPLÁTICA:\n#{lines.join("\n")}"
  end
end
