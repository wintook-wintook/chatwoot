# Dali investiga en la plática · I3 (docs/dali_investiga_en_la_platica_plan.md D1 y D8): con lo que concluyó, ¿contesta Dali o una persona?
#   Support::Investigator::Reply.new(investigation).call → Answer(kind, content, ticket)
#     answer   la causa y qué hacer. Solo si está comprobada, con seguridad alta y el texto se puede mandar sin que nadie lo lea
#     fault    es falla nuestra comprobada: texto fijo y su caso «Falla nuestra», donde queda a quién avisarle
#     person   todo lo demás, también si no terminó: caso del cliente con lo que ya se revisó
#     silent   la persona ya cerró ese problema mientras se investigaba: no se le dice nada
# Lo decide el código con el veredicto ya comprobado (Support::Investigator::Verdict), nunca el modelo. Llamarlo otra vez da lo mismo: queda en
# result['respuesta']. No manda nada: eso es de I4 e I5.
class Support::Investigator::Reply
  Answer = Struct.new(:kind, :content, :ticket)
  PROVEN = %w[configuracion conocimiento limite esperado].freeze
  DISCARDED_MAX = 3

  def initialize(investigation)
    @investigation = investigation
    @session = investigation.support_session
    @found = investigation.result.to_h
  end

  def call
    @investigation.with_lock do
      saved = @investigation.result.to_h['respuesta']
      next Answer.new(saved['kind'], saved['content'], @investigation.case_ticket) if saved

      Support::Escalation.in_portal_locale { decide }.tap { |answer| save(answer) }
    end
  end

  private

  def decide
    return Answer.new('silent') unless @session.open? || @session.case_ticket
    return answer if sure? && client_text
    return fault if sure? && our_fault?

    person
  end

  def sure? = @investigation.status == 'finished' && @investigation.confidence == 'alta'

  # Que falló Meta u otro proveedor solo se dice si la consulta en vivo lo vio.
  def client_text
    return unless PROVEN.include?(@investigation.verdict) || (@investigation.verdict == 'proveedor' && @found['en_vivo'])

    @client_text ||= Support::Investigator::ClientText.safe(@found['para_el_cliente'])
  end

  # Un error de una versión anterior pudo ya estar corregido: no se le promete nada, lo ve una persona.
  def our_fault? = @investigation.verdict == 'codigo' && @found['linea'].present? && !@found['version_anterior'] && Support::Escalation.available?

  def answer = Answer.new('answer', [client_text, discarded].compact.join("\n\n"))

  def discarded
    items = @found['descartado'].to_a.filter_map { |item| Support::Investigator::ClientText.safe(item)&.squish&.delete_suffix('.') }
    t(:discarded, items: items.first(DISCARDED_MAX).join('; ')) if items.any?
  end

  def fault
    ticket = Support::CodeFault.new(@investigation, line: @found['linea'], cause: @found['causa'].to_s,
                                                    error: SupportInternalError.find_by(id: @found['error'])).report!
    @session.escalate!(ticket) if @session.open?
    note_in(ticket)
    Answer.new('fault', Support::Investigator::Draft.new('codigo', nil).text, ticket)
  end

  def person
    return Answer.new('person', t(:no_person)) unless Support::Escalation.available?

    ticket = Support::Escalation.new(@session).raise!
    note_in(ticket)
    Answer.new('person', t(:person, email: @session.user&.email), ticket)
  end

  def note_in(ticket) = ticket.add_internal_note!(content: @found['nota'].presence || t(:unfinished))

  def save(answer)
    @investigation.update!(case_ticket: answer.ticket || @investigation.case_ticket,
                           result: @found.merge('respuesta' => { 'kind' => answer.kind, 'content' => answer.content }))
  end

  def t(key, **) = I18n.t("support.investigator.reply.#{key}", **)
end
