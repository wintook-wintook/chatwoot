# Dali investiga en la plática · I4 (docs/dali_investiga_en_la_platica_plan.md): deja la respuesta en la plática donde se preguntó.
#   Delivery.new(investigation).call             ya terminó (Support::InvestigateJob)
#   Delivery.new(investigation).call(late: true)  pasó el tiempo máximo y no termina (Support::InvestigationTimeoutJob)
# Una sola respuesta: la que llegue primero. Si termina después de haber pasado a una persona, lo que encontró va a la nota del caso.
# Si se preguntó por un canal, la manda Support::Investigator::ChannelDelivery (I5), con el mismo turno que DaliChannels::ReplyJob para que no se
# cruce con otra respuesta: false si Dali está contestando ahí ahora mismo, y hay que intentarlo otra vez.
class Support::Investigator::Delivery
  RETRY = DaliChannels::ReplyJob::RETRY

  def initialize(investigation)
    @investigation = investigation
  end

  def call(late: false)
    return false unless in_turn { deliver(late) }

    Support::Investigator::CaseNote.add(@investigation) unless late
    true
  end

  private

  def asked = @asked ||= PortalChatMessage.where(support_investigation_id: @investigation.id).order(:id).first
  def conversation = asked&.portal_chat&.conversation

  def in_turn(&)
    return DaliChannels::ReplyJob.in_turn(conversation.id, &) if conversation && !@investigation.delivered_at

    yield
    true
  end

  def deliver(late)
    answer_once(late)
  rescue StandardError => e
    raise if conversation.nil?

    # El canal falló: que al menos le llegue por la campanita.
    Rails.logger.error("[investigador] ##{@investigation.id}, canal: #{e.class} #{e.message}")
    # Con datos frescos: lo que se alcanzó a hacer (un caso, por ejemplo) se deshizo.
    @investigation = SupportInvestigation.find(@investigation.id)
    @asked = nil
    answer_once(late, web_only: true)
  end

  def answer_once(late, **)
    @investigation.with_lock do
      next if @investigation.delivered_at

      done = conversation ? Support::Investigator::ChannelDelivery.new(@investigation, asked, **).call(late: late, about: about) : say(late)
      @investigation.update!(delivered_at: Time.current) if done
    end
  end

  def say(late)
    answer = Support::Investigator::Reply.new(@investigation).call(late: late)
    return true if answer.content.blank? || asked.nil?

    chat = asked.portal_chat
    # Lo que conteste («Ya quedó», «Sí, pásala») es de este problema, aunque mientras haya preguntado por otro.
    chat.update!(support_session: @investigation.support_session) if chat.support_account_id == @investigation.account_id
    chat.save_notice!(content: [about, answer.content].compact.join("\n\n"), choices: answer.choices.to_a,
                      support_account_id: @investigation.account_id, support_session: @investigation.support_session,
                      support_investigation: @investigation, case_ticket: (answer.ticket if answer.kind == 'person'))
  end

  # Si mientras tanto preguntó otra cosa, de cuál se le contesta.
  def about
    return unless asked && asked.portal_chat.messages.where(role: 'user').exists?(['id > ?', asked.id])

    problem = @investigation.support_session.problem.squish.truncate(120)
    Support::Escalation.in_portal_locale { I18n.t('support.investigator.reply.about', problem: problem) }
  end
end
