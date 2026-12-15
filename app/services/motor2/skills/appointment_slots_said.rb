# frozen_string_literal: true

# Citas (Motor2::Skills::Appointments), 2026-12-15 (docs/.../Habilidades-del-motor.md):
#   - CORRECCIÓN, para todos los que agendan: la IA buscó horarios con ver_horarios y contestó «¿Con cuál horario te
#     quedas?» sin decir cuáles. Si en este turno salieron horarios y la respuesta no trae ninguno, el código los pone
#     antes de la pregunta final (tal cual salieron: nunca inventados).
#   - COMPORTAMIENTO, solo en los agentes donde se probó (NO_DAY_FUNCTIONS): «Me interesa» → «¿Qué día te gustaría?»;
#     para ofrecer la cita no pregunta el día, busca los más próximos.
module Motor2::Skills::AppointmentSlotsSaid
  NO_DAY_FUNCTIONS = %w[Motor2::Functions::CampaignSeller Motor2::Functions::Prospects Motor2::Functions::Customers].freeze
  NO_DAY = "\n  Para ofrecerle la cita NO le preguntes qué día ni a qué hora: llama ver_horarios (sin «desde») y ofrécele los " \
           'que regrese; si pide otro día u hora, búscalo con ese día.'

  def instructions
    text = super
    no_day? && offers_slots? ? "#{text}#{NO_DAY}" : text
  end

  def polish(reply)
    return super unless missing_slots?(reply)

    rows = @slots_now
    question = reply.to_s[/¿[^¿?]*\?\s*\z/]
    body = question ? reply.to_s.delete_suffix(question).strip : reply.to_s.strip
    list = rows.map { |row| "• #{row[:texto]}#{" con #{row[:con]}" if row[:con].present?}" }.join("\n")
    super([body, list, question].compact_blank.join("\n\n"))
  end

  private

  def offered!(rows)
    @slots_now = rows
    super
  end

  def missing_slots?(reply)
    @slots_now.present? && @slots_now.none? { |row| reply.to_s.include?(row[:inicio].to_s[-5..]) }
  end

  def no_day? = NO_DAY_FUNCTIONS.include?(config.function.class.name)

  # Con «solo la liga de reservas» no hay ver_horarios.
  def offers_slots? = tools.any? { |t| t.dig(:function, :name) == 'ver_horarios' }
end
