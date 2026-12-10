# frozen_string_literal: true

# «Atención a prospectos» › Al calificar (2026-12-10): lo que hace (crear la oportunidad, agendar; se pueden juntar),
# aparte si se lo pasa a una persona, y los mensajes finales que manda el sistema (no la IA). Los agentes de antes solo
# tenían `objective` (handoff | opportunity | collect | appointment): se leen igual que funcionaban.
# Lo incluye Motor2::Functions::Prospects.
module Motor2::Functions::ProspectQualify
  # Al calificarlo (2026-12-10): lo que hace (se pueden juntar) y, aparte, si lo pasa a una persona.
  ACTIONS = %w[opportunity appointment].freeze
  LEGACY_ACTIONS = { 'opportunity' => ['opportunity'], 'appointment' => ['appointment'] }.freeze
  LEGACY_HANDOFF = %w[handoff collect].freeze

  # Lo que hace al calificarlo. Los agentes de antes (solo `objective`) se leen igual que funcionaban.
  def qualify_actions
    raw = answers['qualify_actions']
    raw.nil? ? LEGACY_ACTIONS.fetch(objective, []) : Array(raw) & ACTIONS
  end

  # ¿Al calificarlo (o al agendar) se lo pasa a una persona? Antes: «pasárselo» y «juntar sus datos» sí.
  def qualify_handoff?
    raw = answers['qualify_handoff']
    raw.nil? ? LEGACY_HANDOFF.include?(objective) : raw == true
  end

  def appointment? = qualify_actions.include?('appointment')

  def opportunity? = qualify_actions.include?('opportunity')

  # Con citas, el mensaje final va al agendar (no al calificar).
  def closing_on_booking? = appointment?

  # El mensaje final que manda el sistema (no la IA) en cada salida: 'qualified' (también al agendar), 'handoff', 'discarded'.
  CLOSINGS = { 'qualified' => 'closing_message', 'handoff' => 'handoff_message', 'discarded' => 'discard_message' }.freeze

  def closing_template(kind) = answer(CLOSINGS[kind.to_s]).to_s.strip

  def closing?(kind) = CLOSINGS.key?(kind.to_s) && closing_template(kind).present?

  # «Objetivo cuando califica», con las acciones y si lo pasa.
  def objective_text
    parts = []
    parts << 'crearle la oportunidad de venta' if opportunity?
    parts << 'agendarle una cita' if appointment?
    parts << 'pasárselo a una persona del equipo para que lo atienda' if qualify_handoff?
    parts << 'dejarlo calificado (con sus respuestas) para que el equipo le dé seguimiento' if parts.empty?
    parts.to_sentence(last_word_connector: ' y ', two_words_connector: ' y ')
  end
end
