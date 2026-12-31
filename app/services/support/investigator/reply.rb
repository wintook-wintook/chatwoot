# Dali investiga en la plática · I3 (docs/dali_investiga_en_la_platica_plan.md D1 y D8): con lo que concluyó, ¿contesta Dali o una persona?
#   Support::Investigator::Reply.new(investigation).call → Answer(kind, content, ticket, choices)
#     answer   la causa y qué hacer. Solo si está comprobada, con seguridad alta y el texto se puede mandar sin que nadie lo lea. Que el sistema
#              «no hace eso» (limite) lo dice una persona
#     fault    es falla nuestra comprobada: texto fijo y su caso «Falla nuestra», donde queda a quién avisarle
#     person   todo lo demás, también si no terminó o tardó de más (late): caso del cliente con lo ya revisado. Según el Centro de ayuda
#              (community['deep_review']['no_cause']), se levanta solo ('raise') o se le pregunta antes ('ask')
#     silent   la persona ya cerró ese problema mientras se investigaba, o ya lo atiende alguien (place: :quiet): no se le dice nada
# place: :web, :channel (preguntó por WhatsApp, Telegram…) o :quiet.
# Lo decide el código con el veredicto ya comprobado (Support::Investigator::Verdict), nunca el modelo. Llamarlo otra vez da lo mismo: queda en
# result['respuesta']. No manda nada: eso es de Support::Investigator::Delivery.
class Support::Investigator::Reply
  Answer = Struct.new(:kind, :content, :ticket, :choices)
  # «limite» no: un error nuestro que no truena se lee en el código como si fuera la regla del sistema (la mención en una nota privada, I6).
  PROVEN = %w[configuracion conocimiento esperado].freeze
  NOTHING_TO_FIX = %w[esperado].freeze # «Ya quedó» no aplica
  DISCARDED_MAX = 3
  # Lo encontrado no se cuenta si apunta a algo nuestro (codigo, limite, ia): lo dice una persona.
  MAY_TELL = %w[sin_confirmar proveedor configuracion conocimiento esperado].freeze
  FOUND_MAX = 2

  def initialize(investigation)
    @investigation = investigation
    @session = investigation.support_session
  end

  def call(late: false, place: :web)
    @investigation.with_lock do
      @found = @investigation.result.to_h
      @late = late
      @place = place
      saved = @found['respuesta']
      next Answer.new(saved['kind'], saved['content'], @investigation.case_ticket, saved['choices'].presence) if saved

      Support::Escalation.in_portal_locale { decide }.tap { |answer| save(answer) }
    end
  end

  private

  def decide
    return Answer.new('silent') unless @session.open? || @session.case_ticket
    return likely if same_again? && client_text

    (certain if sure?) || person
  end

  def certain
    return answer if client_text

    fault if our_fault?
  end

  def sure? = @investigation.status == 'finished' && @investigation.confidence == 'alta'

  # Dali ya se lo había dicho, dijo «Sigue igual», y a fondo vuelve a salir lo mismo con seguridad media: decir «no pude confirmar» lo negaba.
  def same_again?
    @investigation.status == 'finished' && @investigation.confidence == 'media' && @session.still_failing_count.positive? &&
      @found['hallazgos'].to_a.intersect?(@session.causes.pluck('code'))
  end

  # Que falló Meta u otro proveedor solo se dice si la consulta en vivo lo vio.
  def client_text
    return unless PROVEN.include?(@investigation.verdict) || (@investigation.verdict == 'proveedor' && @found['en_vivo'])

    @client_text ||= Support::Investigator::ClientText.safe(@found['para_el_cliente'])
  end

  # Un error de una versión anterior pudo ya estar corregido: no se le promete nada, lo ve una persona.
  def our_fault? = @investigation.verdict == 'codigo' && @found['linea'].present? && !@found['version_anterior'] && Support::Escalation.available?

  def answer = Answer.new('answer', [client_text, discarded].compact.join("\n\n"), nil, answer_choices)

  def likely = Answer.new('answer', "#{t(:likely)} #{client_text}", nil, answer_choices)

  # Los mismos botones que después de un diagnóstico (PortalCommunity::SupportOutcome). Si no hay nada que arreglar, solo la persona.
  def answer_choices
    return PortalCommunity::FaultReply.choices unless NOTHING_TO_FIX.include?(@investigation.verdict)

    [I18n.t('portal_community.ui.chat_handoff')] if portal.chat_case_enabled?
  end

  def discarded
    items = @found['descartado'].to_a.filter_map { |item| Support::Investigator::ClientText.safe(item)&.squish&.delete_suffix('.') }
    t(:discarded, items: items.first(DISCARDED_MAX).join('; ')) if items.any?
  end

  def fault
    ticket = Support::CodeFault.new(@investigation, line: @found['linea'], cause: @found['causa'].to_s,
                                                    error: SupportInternalError.find_by(id: @found['error'])).report!
    @session.escalate!(ticket) if @session.open?
    ticket.add_internal_note!(content: @found['nota']) if @found['nota']
    Answer.new('fault', Support::Investigator::Draft.new('codigo', nil).text, ticket)
  end

  def person
    return Answer.new('silent') if @place == :quiet
    return Answer.new('person', t(:no_person)) unless Support::Escalation.available?
    return ask_first if asks_first?

    ticket = Support::Escalation.new(@session).raise!
    Support::Investigator::CaseNote.attach(@session, ticket)
    Answer.new('person', "#{reason} #{t(@place == :channel ? :passed_channel : :passed, email: @session.user&.email)}", ticket)
  end

  def reason = @late ? t(:late) : [t(:no_cause), found].compact.join(' ')

  # No confirmó la causa, pero una revisión sí encontró algo mal y lo cita: se dice, sin darlo por seguro. El texto es de la revisión.
  def found
    return unless @investigation.status == 'finished' && MAY_TELL.include?(@investigation.verdict)

    texts = @found['encontrado'].to_a.filter_map { |text| Support::Investigator::ClientText.safe(local_times(text)) }
    t(:found, items: texts.first(FOUND_MAX).join(' ')) if texts.any?
  end

  def local_times(text) = Support::Investigator::LocalTimes.call(text, @session.account)

  # Si ya tenía caso no hay nada que preguntar. El «sí» lo atiende PortalCommunity::HumanHandoff, que es quien conoce estos botones.
  def asks_first? = @session.open? && portal.deep_review['no_cause'] == 'ask' && handoff.available?
  def ask_first = Answer.new('person', "#{reason} #{t(:ask)}", nil, handoff.offer[:choices])
  def handoff = PortalCommunity::HumanHandoff.new(portal: portal, chat: nil, user: @session.user)
  def portal = @portal ||= Support::Escalation.portal

  def save(answer)
    @investigation.reload # la nota del caso se anotó aparte (CaseNote)
    result = @investigation.result.to_h.merge('respuesta' => { 'kind' => answer.kind, 'content' => answer.content, 'choices' => answer.choices.to_a })
    result['anotada'] = true if answer.kind == 'fault'
    @investigation.update!(case_ticket: answer.ticket || @investigation.case_ticket, result: result)
  end

  def t(key, **) = I18n.t("support.investigator.reply.#{key}", **)
end
