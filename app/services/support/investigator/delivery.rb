# Dali investiga en la plática · I4 (docs/dali_investiga_en_la_platica_plan.md): deja la respuesta en la plática donde se preguntó.
#   Delivery.new(investigation).call             ya terminó (Support::InvestigateJob)
#   Delivery.new(investigation).call(late: true)  pasó el tiempo máximo y no termina (Support::InvestigationTimeoutJob)
# Una sola respuesta: la que llegue primero. Si termina después de haber pasado a una persona, lo que encontró va a la nota del caso.
class Support::Investigator::Delivery
  def initialize(investigation)
    @investigation = investigation
  end

  def call(late: false)
    message = nil
    @investigation.with_lock do
      next if @investigation.delivered_at

      message = say(Support::Investigator::Reply.new(@investigation).call(late: late))
      @investigation.update!(delivered_at: Time.current)
    end
    Support::Investigator::CaseNote.add(@investigation) unless late
    message
  end

  private

  def asked = @asked ||= PortalChatMessage.where(support_investigation_id: @investigation.id).order(:id).first

  def say(answer)
    return if answer.content.blank? || asked.nil?

    chat = asked.portal_chat
    # Lo que conteste («Ya quedó», «Sí, pásala») es de este problema, aunque mientras haya preguntado por otro.
    chat.update!(support_session: @investigation.support_session) if chat.support_account_id == @investigation.account_id
    chat.save_notice!(content: [about(chat), answer.content].compact.join("\n\n"), choices: answer.choices.to_a,
                      support_account_id: @investigation.account_id, support_session: @investigation.support_session,
                      support_investigation: @investigation, case_ticket: (answer.ticket if answer.kind == 'person'))
  end

  # Si mientras tanto preguntó otra cosa, de cuál se le contesta.
  def about(chat)
    return unless chat.messages.where(role: 'user').exists?(['id > ?', asked.id])

    problem = @investigation.support_session.problem.squish.truncate(120)
    Support::Escalation.in_portal_locale { I18n.t('support.investigator.reply.about', problem: problem) }
  end
end
