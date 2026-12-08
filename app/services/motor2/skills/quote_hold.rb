# frozen_string_literal: true

# «Atención a prospectos» › Precios y cotización (2026-12-08): «Si pide su cotización antes de terminar tus preguntas…
# primero las preguntas». Aunque llegue directo a un producto (un auto, un servicio), se le hacen las preguntas; mientras,
# sí se le dan precios y se va armando su cotización en el chat. Si la vuelve a pedir en otro mensaje, ya se le manda (como
# «pide hablar con una persona»). Lo incluye Motor2::Skills::Quote.
#   memoria: state['quote_held'] = el mensaje del cliente en que se detuvo
module Motor2::Skills::QuoteHold
  private

  QUOTE_ASK = /cotizaci|m[aá]nd(a|e)(me)?l[ao]|env[ií](a|e)(me)?l[ao]|p[aá]sa(me)?l[ao]|la\s+quiero|ya\s+la\s+quiero/i

  # Pidió su cotización (aunque el modelo no llamara cotizar): al terminar las preguntas se le manda (Qualify#next_step).
  def note_quote_asked(history)
    said = Array(history).reverse.find { |m| m[:role].to_s == 'user' }.to_h[:content].to_s
    state['quote_asked'] = true if said.match?(QUOTE_ASK)
  end

  # Lo que falta antes de armarla: sus datos obligatorios o (con «después de tus preguntas») sus preguntas.
  def before_quote
    data = missing_contact
    return { error: "Antes de cotizar pídele su #{data.join(' y ')} (en una pregunta) y guárdalo con actualizar_contacto." } if data.any?

    hold_quote if hold_quote?
  end

  def hold_quote?
    return false unless function.respond_to?(:quote_after_questions?) && function.quote_after_questions?
    return false if asked_again?

    Array(@turn.qualify_skill&.pending_now).any?
  end

  # La volvió a pedir en otro mensaje (no el mismo en que se detuvo).
  def asked_again?
    said = @turn.last_customer.to_s
    state['quote_held'].present? && said != state['quote_held'] && said.match?(QUOTE_ASK)
  end

  def hold_quote
    state['quote_held'] = @turn.last_customer.to_s.first(300)
    pending = @turn.qualify_skill.pending_now
    { error: "Todavía no se la mandes: faltan #{pending.size} pregunta(s) para calificarlo. Dile con amabilidad que con gusto " \
             "se la mandas y que antes necesitas unos datos, y haz la pendiente: «#{pending.first[:ask]}». Mientras, sí puedes " \
             'darle precios y agregarlo a su cotización. Si la vuelve a pedir, entonces sí la mandas.' }
  end
end
