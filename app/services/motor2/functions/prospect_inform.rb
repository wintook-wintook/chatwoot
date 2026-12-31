# frozen_string_literal: true

# «Atención a prospectos» › agente que informa y no califica (2026-12-30, para cualquier giro). Cuatro respuestas nuevas del
# asistente, apagadas de fábrica; sin contestarlas, nada de aquí actúa:
#   offer_steps        «Precio normal, Primera beca, Segunda beca»: los renglones de tus fichas, en orden. Da el precio y cada
#                      oferta solo si el cliente objeta, una por mensaje y por ficha (Motor2::Skills::OfferSteps)
#   attend_mode        inform = resuelve dudas y da información: sin preguntas de la empresa, sin calificar, sin citas ni
#                      oportunidad, y sin terminar la plática
#   farewell_message   la despedida de la empresa: va tal cual (con sus renglones) cuando el cliente solo se despide, y la
#                      conversación NO se cierra; con ella, el agente ya no descarta (Motor2::FixedReplies)
#   after_handoff      share = si pide una persona, le da el contacto de handoff_message y sigue: no pasa, asigna ni pausa
# Lo antepone Motor2::Functions::Prospects.
module Motor2::Functions::ProspectInform
  ATTEND_MODES = %w[inform].freeze

  # --- solo informar, sin calificar ----------------------------------------------------------------------------------
  def informs? = answer(:attend_mode) == 'inform'

  def questions = informs? ? [] : super

  def required_contact = informs? ? [] : super

  def qualify_actions = informs? ? [] : super

  def qualify_handoff? = informs? ? false : super

  def skills = informs? ? super.merge('qualify' => { 'on' => false }) : super

  def handoff_when = informs? ? 'pide hablar con una persona (como dice CÓMO PLATICAS) o se molesta' : super

  # --- despedida sin cerrar ------------------------------------------------------------------------------------------
  def farewell_message = answer(:farewell_message).to_s.strip.presence

  # Con despedida propia, «no me interesa» o «gracias» no cierran la conversación.
  def discards? = farewell_message.nil?

  # --- el contacto del asesor, sin pasar la plática ------------------------------------------------------------------
  # Sin el mensaje con el contacto no hay qué dar: se pasa como siempre.
  def shares_contact? = answer(:after_handoff) == 'share' && answer(:handoff_message).to_s.strip.present?

  def human_now? = shares_contact? ? false : super

  def advisor_topic(said) = shares_contact? ? nil : super

  # Lo que hace si busca y no encuentra (Motor2::Skills::Knowledge#not_found); nil = como siempre.
  def unknown_text = ('dilo con naturalidad y, si le sirve, dale el contacto del asesor (SI PIDE UNA PERSONA)' if shares_contact?)

  # Lo que dice «TU OBJETIVO» (Motor2::Prompt); nil = el del agente.
  def prompt_objective = ('Atender a quien escribe, resolver sus dudas y darle la información que necesita para decidirse.' if informs?)

  # --- precio y ofertas paso a paso ----------------------------------------------------------------------------------
  # Los rótulos, en orden (vacío = la ficha se le enseña completa al agente, como siempre).
  def offer_labels = Motor2::OfferSheet.labels(answer(:offer_steps))

  private

  def role_block = informs? ? Motor2::Functions.puesto('prospects_inform') : super

  def business_block = informs? ? super.sub(/ \(úsalo para explicar;[^)]*\)/, ' (úsalo para explicar)') : super

  def company_block = informs? ? "LO QUE PIDIÓ LA EMPRESA (si contradice lo anterior, gana esto):\n- Tono: #{config.tone_text}." : super

  def questions_block = informs? ? '' : super

  def talk_block
    text = super
    text = text.sub(person_rule, share_rule) if shares_contact?
    informs? ? text.gsub(PENDING, '') : text
  end

  # La regla de siempre de «pide una persona», que aquí se cambia.
  def person_rule
    rules = Motor2::Functions::ProspectRules
    rules.rule_text(answers, 'human', rules.choice(answers, 'human'))
  end

  def share_rule = [SHARE_RULE, ("También si pide: #{answer(:pass_when).to_s.squish}." if answer(:pass_when).present?)].compact.join(' ')

  SHARE_RULE = 'SI PIDE UNA PERSONA, un asesor, o algo que solo resuelve el equipo: dale el contacto que viene en CONTACTO DEL ASESOR y ' \
               'sigue ayudándole. No digas que lo pasas, que ya avisaste ni que le van a escribir.'

  def contact_block = [super, ("CONTACTO DEL ASESOR: #{answer(:handoff_message).to_s.squish}" if shares_contact?)].compact_blank.join("\n\n")

  # Las reglas de «Cómo platica» regresan a la pregunta pendiente: aquí no hay.
  PENDING = /,?\s(y,\s)?en\sel\smismo\smensaje,\s(regresa\sa|sigue\scon)\sla\spregunta\s(que\squedó\s)?pendiente|
             ,?\sy\ssigue\scon\s(la\spregunta\spendiente|sus\spreguntas)/x
end
