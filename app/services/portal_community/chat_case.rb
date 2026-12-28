# Centro de ayuda · caso al acabarse los intentos del chat (docs/centro_ayuda_casos_plan.md F1).
#
# Cuando la persona dice que la respuesta no le sirvió y el chat ya no tiene más intentos, se levanta un caso en
# Tickets con lo que faltó. Lo que el portal configura vive en portal.community['case'] (PortalCommunity).
#
#   due?(message)    ¿ya toca? (👎 definitivo, «no encontré otra respuesta» o el chat no supo — D1, D2)
#   raise!(message)  lo levanta, una sola vez por pregunta y hasta el tope del portal (community['limits']
#                    cases_per_visitor, D4); devuelve el CaseTicket o nil
#
# `message` es siempre la ÚLTIMA respuesta de la cadena de intentos. El caso se guarda en la PRIMERA (root),
# que es la llave de «esta pregunta ya tiene caso».
class PortalCommunity::ChatCase
  WAIT_FOR_REASON = 10.minutes # D1: si no escribe «¿Qué faltó?», se levanta solo después de esto
  TITLE_MAX = 120
  SHORT_WORDS = 4
  PREVIOUS = 6

  attr_reader :portal, :message

  def initialize(portal, message)
    @portal = portal
    @message = message
  end

  def root = @root ||= message.attempts_chain.last

  def chain = @chain ||= message.attempts_chain

  def due?
    return false unless portal.chat_case_enabled? && message.role == 'assistant'
    return false if settled?

    message.answered ? final_down? : true
  end

  # Ya tiene caso, dijo que sí le sirvió, después pidió a una persona (HumanHandoff ya levantó el caso) o falta calificar un intento más nuevo.
  def settled? = root.case_ticket_id.present? || chain.any? { |m| m.rating == 'up' } || newer_answer? || handed_off?

  # Hay un intento más nuevo que sí contestó: se espera a que lo califique. («No encontré otra» no cuenta.)
  def newer_answer? = PortalChatMessage.exists?(retry_of_id: message.id, answered: true)

  def handed_off? = company_messages.where(support: true).where.not(case_ticket_id: nil).exists?(['id > ?', message.id])

  # Con el motivo escrito se levanta al momento; si no, el job lo intenta al pasar WAIT_FOR_REASON.
  def schedule_or_raise!
    return unless due?
    return raise! if reason.present?

    PortalCommunity::ChatCaseJob.set(wait: WAIT_FOR_REASON).perform_later(message.id)
    nil
  end

  def raise!
    root.with_lock do
      next unless due? && !self.class.over_limit?(portal, root.portal_chat.visitor_key)

      ticket = self.class.in_locale(portal) { create_ticket }
      root.update!(case_ticket_id: ticket.id)
      ticket
    end
  rescue StandardError => e
    Rails.logger.error "[PortalCommunity::ChatCase] portal #{portal.id} respuesta #{message.id}: #{e.message}"
    nil
  end

  # D6: si después dice que sí le sirvió, el caso se queda y se le agrega una nota.
  def self.rated_up(message)
    ticket = message.attempts_chain.last.case_ticket
    return if ticket.nil?

    portal = message.portal_chat.portal
    ticket.add_internal_note!(content: in_locale(portal) { I18n.t('portal_community.chat_case.rated_up_note') })
  rescue StandardError => e
    Rails.logger.error "[PortalCommunity::ChatCase] nota de 👍 en el caso #{ticket&.id}: #{e.message}"
  end

  # D4: cuántos casos puede levantar una persona al día en este portal.
  def self.over_limit?(portal, visitor_key)
    PortalChatMessage.joins(:portal_chat, :case_ticket).where(portal_chats: { portal_id: portal.id, visitor_key: visitor_key })
                     .where(case_tickets: { created_at: Time.current.beginning_of_day.. })
                     .distinct.count(:case_ticket_id) >= portal.chat_limit(:cases_per_visitor)
  end

  # El caso se escribe en el idioma principal del portal, también cuando lo levanta el job (que no trae idioma).
  def self.in_locale(portal, &)
    wanted = portal.default_locale.to_s
    available = I18n.available_locales.map(&:to_s)
    locale = [wanted, wanted.split('_').first].find { |code| available.include?(code) }
    I18n.with_locale(locale || I18n.default_locale, &)
  end

  def settings = portal.chat_case

  def internal? = settings['mode'] == 'internal' || portal.dali_portal?

  def question = root.question.to_s

  # Lo que escribió en «¿Qué faltó?» (puede haberlo puesto en cualquier intento de la cadena).
  def reason = chain.filter_map { |m| m.reason.presence }.first

  # «si» o «y donde esta eso» no dicen nada solos: se antepone la última pregunta completa de la plática.
  def title
    asked = [short_question? ? previous_question : nil, question].compact.map { |text| text.squish.truncate(TITLE_MAX) }
    "#{I18n.t('portal_community.chat_case.title_prefix')} · «#{asked.join(' → ')}»"
  end

  def description
    t = ->(key, **opts) { I18n.t("portal_community.chat_case.#{key}", **opts) }
    [
      "**#{t.call(:question)}**\n#{question}",
      previous_text && "**#{t.call(:previous)}**\n#{previous_text}",
      "**#{t.call(:missing)}**\n#{reason.presence || t.call(:no_reason)}",
      "**#{t.call(:answers)}**\n#{answers_text}",
      "**#{t.call(:visitor)}**\n#{visitor_text}",
      "**#{t.call(:portal)}**\n#{portal.name} · #{chat.team_url}"
    ].compact.join("\n\n")
  end

  private

  def final_down?
    message.rating == 'down' && !message.retryable?(portal.community['chat_retries'])
  end

  def chat = root.portal_chat

  # Solo lo de la empresa de esta respuesta: el caso no lleva lo de otra (docs/soporte_eficiente_plan.md F2).
  def company_messages = chat.company_messages(root.support_account_id)

  # También un botón («Cambiar a Grúas del Norte»): no dice qué preguntó.
  def short_question? = question.split.size <= SHORT_WORDS || previous.last&.choices.to_a.include?(question)

  # Lo que se dijo antes de la pregunta, del más viejo al más nuevo.
  def previous = @previous ||= root.question_message ? company_messages.where(id: ...root.question_message.id).reorder(:id).last(PREVIOUS) : []

  def previous_question
    previous.reverse.find { |m| m.role == 'user' && m.content.split.size > SHORT_WORDS }&.content
  end

  def previous_text
    previous.map { |m| "- #{m.role == 'user' ? '👤' : '🤖'} #{m.content.squish.truncate(300)}" }.join("\n").presence
  end

  def answers_text
    ids = chain.flat_map(&:article_ids).uniq
    articles = portal.articles.where(id: ids).pluck(:id, :title).to_h
    chain.reverse.each_with_index.map do |answer, index|
      cited = answer.article_ids.filter_map { |id| articles[id] }
      line = "#{index + 1}. #{answer.content.to_s.squish.truncate(400)}"
      line += "\n   #{I18n.t('portal_community.chat_case.cited')}: #{cited.join(', ')}" if cited.any?
      line
    end.join("\n")
  end

  def visitor_text
    who = [chat.author_name, chat.author_email].compact_blank.join(' · ')
    who = "#{who} · #{root.support_account.name} (##{root.support_account_id})" if root.support_account
    chat.user_id ? "#{who} (#{I18n.t('portal_community.chat_case.panel_user')} ##{chat.user_id})" : who
  end

  def create_ticket
    ticket = internal? ? create_internal : create_for_customer
    apply_routing(ticket)
    # Los de Dali siempre con quién los vea; en el portal de un cliente se respeta «Sin asignar».
    portal.dali_portal? ? Support::CaseOwner.ensure!(ticket, agent(settings['requester_id'])) : ticket
  end

  def create_internal
    account = portal.account
    Cases::OrchestratorService.new(account: account).create_internal(
      requester: account.users.find(settings['requester_id']), title: title, description: description,
      case_type_id: settings['case_type_id'], priority: settings['priority'],
      assignee: agent(settings['assignee_id']), team: team(settings['team_id'])
    )
  end

  # D7 (ajustada): el Centro de ayuda no tiene bandeja propia (no es el User Portal de Tickets), así que el caso del
  # cliente se liga al contacto de su correo confirmado, sin conversación; el equipo le escribe desde el caso.
  def create_for_customer
    Cases::OrchestratorService.new(account: portal.account, contact: customer_contact).create_from_portal(
      title: title, description: description, case_type_id: settings['case_type_id'], priority: settings['priority']
    )
  end

  def customer_contact
    email = chat.author_email.to_s.strip.downcase
    raise ArgumentError, 'el visitante no tiene correo' if email.blank?

    contacts = portal.account.contacts
    contacts.find_by('LOWER(email) = ?', email) || contacts.create!(name: chat.author_name.presence || email, email: email)
  end

  # En el del cliente, la prioridad, el agente y el equipo se ponen después del alta (las reglas ya corrieron).
  def apply_routing(ticket)
    return if internal?

    attrs = {}
    if (assignee = agent(settings['assignee_id']))
      attrs[:assignee] = assignee
      attrs[:assignee_type] = :agent
    end
    if (chosen_team = team(settings['team_id']))
      attrs[:team] = chosen_team
      attrs[:assignee_type] ||= :team
    end
    ticket.update!(attrs) if attrs.any?
  end

  def agent(id) = id && portal.account.users.find_by(id: id)

  def team(id) = id && portal.account.teams.find_by(id: id)
end
