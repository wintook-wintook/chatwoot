# frozen_string_literal: true

# Plan-Encuestas › en el agente (2026-12-09): cada encuesta que se le manda al cliente (por el cierre de un caso, una
# visita, un evento, una renovación… Surveys::Triggers) se integra sola al agente listo que lo atiende, como si la
# supiera desde el inicio. No es un agente aparte: el agente sigue con sus reglas (tono, áreas, a quién pasa).
#   - sabe qué encuestas tiene sin contestar, por qué se le mandó cada una, cuándo, su liga y sus preguntas;
#   - si pregunta qué es, le explica y le da su liga; si da la calificación o respuestas en el chat, las guarda en esa
#     encuesta (contestar_encuesta → Surveys::Recorder, canal «agent»: cuentan igual en informes y en lo que sigue);
#   - si trae una queja o pide algo, atiende eso primero y no le insiste; por su cuenta la menciona a lo más una vez.
# Solo con el módulo Encuestas y agentes de una función (agentes listos). Sin conversación (Probar) no hay encuestas.
class Motor2::Skills::SurveyInvites < Motor2::Skills::Base
  WINDOW = 14.days
  MAX = 3
  ORIGIN = { 'case_closed' => 'al cerrar su caso', 'case_stage' => 'por su caso', 'visit_done' => 'después de su visita',
             'event_attended' => 'por el evento al que asistió', 'contract_renewal' => 'por la renovación de su contrato',
             'conversation_resolved' => 'al terminar su plática', 'appointment_held' => 'después de su cita' }.freeze
  RANGES = { 'nps' => '0 a 10', 'rating' => '1 a 5', 'ces' => '1 a 7', 'yesno' => 'sí o no' }.freeze

  def self.key = 'survey_invites'

  def on? = config.function.present? && contact.present? && config.account.capability?(:surveys) && invitations.any?

  def tools
    [fn('contestar_encuesta', 'Guarda lo que el cliente contestó en el chat de una ENCUESTA QUE LE MANDAMOS (su calificación, ' \
                              'una opción o su comentario).',
        { encuesta: { type: 'integer', description: 'Su número en ENCUESTAS QUE LE MANDAMOS' },
          respuestas: { type: 'array', items: { type: 'object', required: %w[pregunta valor],
                                                properties: { pregunta: { type: 'integer', description: 'Número de la pregunta' },
                                                              valor: STR } } } }, %w[encuesta respuestas])]
  end

  def instructions
    <<~TEXT.strip
      - ENCUESTAS QUE LE MANDAMOS: si el cliente habla de una (pregunta qué es, dice una calificación o un comentario),
        atiéndelo: explícale para qué es y dale su liga tal cual. Si contesta en el chat, guárdalo con contestar_encuesta
        (lo que no dijo no lo inventes). Si trae una queja o pide algo, atiende eso primero como siempre y no le insistas
        con la encuesta. Por tu cuenta menciónala a lo más una vez y nunca en medio de una queja o de una venta.
    TEXT
  end

  TALKS_ABOUT = /encuesta|calific|opini[oó]n|\b(le\s+pongo|un|una)\s+\d+\b|del\s+\d+\s+al\s+\d+/i

  def prepare(history)
    list = Array(history)
    @said = list.select { |m| m[:role].to_s == 'assistant' }.map { |m| m[:content].to_s }.join("\n")
    @customer = list.reverse.find { |m| m[:role].to_s == 'user' }&.dig(:content).to_s
  end

  # Habla de la encuesta (o da una calificación): lo último que lee el modelo, con la liga tal cual.
  def turn_note
    return '' unless @customer.to_s.match?(TALKS_ABOUT)

    inv = invitations.last
    "Puede ser sobre la encuesta «#{inv.survey.name}»: si pregunta qué es, explícale en una frase y dale su liga tal cual " \
      "(#{inv.url}); si da calificaciones o comentarios, guárdalos con contestar_encuesta (todas las que dijo juntas)."
  end

  def memory
    lines = invitations.each_with_index.map { |inv, i| line(inv, i + 1) }
    "ENCUESTAS QUE LE MANDAMOS (sin contestar):\n#{lines.join("\n")}"
  end

  def call(_name, args)
    invitation = invitations[args['encuesta'].to_i - 1]
    return { error: 'No hay esa encuesta en ENCUESTAS QUE LE MANDAMOS.' } unless invitation

    raw = answers(invitation.survey, args['respuestas'])
    return { error: 'No entendí a qué pregunta va cada respuesta.' } if raw.empty?

    record(invitation, raw)
  end

  private

  def contact = @turn.conversation&.contact

  def invitations
    @invitations ||= SurveyInvitation.where(account_id: config.account.id, contact_id: contact.id, status: %i[sent pending])
                                     .where(sent_at: WINDOW.ago..).includes(:survey, :survey_trigger, :case_ticket)
                                     .order(:sent_at).select(&:open?).last(MAX)
  end

  def line(inv, number)
    reminded = @said.to_s.include?(inv.url) ? ' · YA se la recordaste: no la menciones si él no la saca' : ''
    "#{number}. «#{inv.survey.name}» — #{origin(inv)}, #{time_ago(inv.sent_at)} · liga: #{inv.url}#{reminded}\n   " \
      "Preguntas: #{questions_text(inv.survey)}"
  end

  def origin(inv) = [ORIGIN[inv.survey_trigger&.event], inv.case_ticket&.folio].compact.join(' ').presence || 'se la mandó el equipo'

  def questions_text(survey)
    survey.questions.each_with_index.map do |q, i|
      extra = RANGES[q['type']] || q['options'].presence&.join(', ')
      "#{i + 1}) #{q['text']}#{" (#{extra})" if extra}"
    end.join(' ')
  end

  def time_ago(at) = "hace #{ActionController::Base.helpers.time_ago_in_words(at, locale: :es)}"

  # { 'q1' => '9', 'why' => 'Tardaron' } con el número de cada pregunta.
  def answers(survey, rows)
    Array(rows).each_with_object({}) do |row, out|
      question = survey.questions[row.to_h['pregunta'].to_i - 1]
      out[question['key']] = row.to_h['valor'].to_s.strip if question && row.to_h['valor'].present?
    end
  end

  # En «Probar» se revisa igual (falta lo obligatorio, ya contestada) pero no se guarda.
  def record(invitation, raw)
    ActiveRecord::Base.transaction(requires_new: true) do
      Surveys::Recorder.new(invitation.survey, raw, channel: 'agent', invitation: invitation, contact: contact,
                                                    case_ticket: invitation.case_ticket, evaluated_user: invitation.evaluated_user).call
      raise ActiveRecord::Rollback if test?
    end
    trace.event(:encuesta, "«#{invitation.survey.name}» contestada en el chat#{' (prueba: no se guarda)' if test?}")
    { ok: true, nota: 'Guardada. Agradécele con una frase (sin volver a preguntar).' }
  rescue Surveys::Recorder::Invalid => e
    Support::InternalErrors.record(e, source: 'agent_2', level: 'warning')
    { error: "#{e.message} Pregúntale lo que falta (una pregunta a la vez) o recuérdale su liga." }
  end
end
