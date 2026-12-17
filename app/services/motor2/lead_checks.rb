# frozen_string_literal: true

# Campaña Conseguir prospectos — contestó la última pregunta y hay que pasarlo (2026-12-17): si la IA no usó
# le_interesa, lo pasa el código. Lo incluye Motor2::CommunicateChecks (usa @mode, @decision, @trace y #find_skill).
module Motor2::LeadChecks
  LEAD_TEXT = ['¡Gracias! Con eso, en un momento te contacta una persona del equipo. 😊',
               '¡Gracias! Con eso, en un momento le contacta una persona del equipo. 😊'].freeze

  private

  def ensure_lead(_messages, text)
    return text unless @mode == :reply && @decision.nil? && find_skill('lead')&.complete?

    campaign = find_skill('campaign')
    if @config.function.goal == 'appointment' # ya tiene sus respuestas: siguen los horarios
      campaign.lead_gate
      return text
    end

    @trace.event(:revision, 'ya contestó: se pasa')
    campaign.pass_lead!
    lead_farewell(text)
  end

  # Si en el mismo mensaje preguntó algo, va la respuesta y la despedida. Vacío: contesta quien sigue o va el mensaje final.
  def lead_farewell(text)
    return '' if @silent || handoff_closing?

    kept = without_last_question(text) if Motor2::Skills::QualifyFlow.asking_info?(@last_customer)
    [kept, speak(LEAD_TEXT)].compact_blank.join("\n\n")
  end
end
