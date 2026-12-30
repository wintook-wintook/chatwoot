# Mejoras del agente de soporte · F2 (docs/mejoras_agente_soporte_plan.md): «quiero hablar con una persona» en el chat de
# Dali. No hay chat en vivo (D1): se levanta un caso interno con la plática y el equipo le escribe a su correo. El equipo,
# el agente y el tipo de caso son los de la configuración del portal (community['case']).
#   offer                    → { ask:, choices: } «¿Se lo paso?» Sí / No
#   reply(history, text)     → si contesta a esa pregunta: { content:, ticket: }; si no, nil (sigue el modelo)
# El «sí» lo decide el código, no el modelo: solo vale justo después de la pregunta.
# Una plática = un caso por empresa: si ya tenía uno (del chat o de la revisión), se le agrega la nota.
class PortalCommunity::HumanHandoff
  SCOPE = 'portal_community.chat.handoff'.freeze
  AFFIRMATIVE = 's[ií]|claro|ok(?:ay)?|dale|adelante|de acuerdo|por favor'.freeze
  YES = /\A(?:#{AFFIRMATIVE})(?:[\s,.!]+(?:#{AFFIRMATIVE}|gracias|p[aá]sal[ao]|p[aá]samelo|hazlo|quiero))*[\s.!]*\z/i
  NO = /\Ano(?:[\s,.!]+(?:gracias|as[ií] est[aá] bien|por ahora))*[\s.!]*\z/i
  MESSAGES = 30
  TITLE_MAX = 120

  def initialize(portal:, chat:, user:)
    @portal = portal
    @chat = chat
    @user = user
  end

  def available? = @portal.chat_case_enabled?

  def offer = { ask: t(:ask), choices: [t(:yes), t(:no)] }

  def reply(history, text)
    last = history.last
    return unless last&.role == 'assistant' && last.choices.to_a.include?(t(:yes))

    answer = text.to_s.squish
    return { content: t(:declined) } if said?(answer, :no, NO)

    pass if said?(answer, :yes, YES)
  end

  private

  def said?(answer, button, words) = answer == t(button) || answer.match?(words)

  def t(key, **) = I18n.t("#{SCOPE}.#{key}", **)

  def pass
    return { content: t(:unavailable) } unless available?

    ticket = @chat.with_lock { existing_ticket || (over_limit? ? nil : create_ticket) }
    return { content: t(:limit) } if ticket.nil?

    in_locale { Support::Investigator::CaseNote.attach(@chat.support_session, ticket) }
    { content: t(:done, email: @user.email), ticket: ticket }
  rescue StandardError => e
    Rails.logger.error("[PortalCommunity::HumanHandoff] plática #{@chat.id}: #{e.class} #{e.message}")
    { content: t(:unavailable) }
  end

  def over_limit? = PortalCommunity::ChatCase.over_limit?(@portal, @chat.visitor_key)

  def existing_ticket
    ticket = @chat.support_session&.case_ticket || @chat.company_messages.where.not(case_ticket_id: nil).reorder(:id).last&.case_ticket
    return if ticket.nil?

    in_locale { ticket.add_internal_note!(content: "#{t(:note)}\n\n#{who}\n\n#{full_chat}\n\n#{transcript}") }
    ticket
  end

  # Con una revisión abierta, el caso lleva además lo que se revisó (Support::Escalation).
  def create_ticket
    session = @chat.support_session
    return Support::Escalation.new(session).raise!(note: in_locale { "#{t(:note)}\n\n#{full_chat}\n\n#{transcript}" }) if session&.open?

    in_locale { create_internal }
  end

  def create_internal
    settings = @portal.chat_case
    account = @portal.account
    asker = account.users.find(settings['requester_id'])
    ticket = Cases::OrchestratorService.new(account: account).create_internal(
      requester: asker, title: "#{t(:title)} · «#{topic}»",
      description: "**#{t(:note)}**\n\n#{who}\n\n#{full_chat}\n\n#{transcript}",
      case_type_id: settings['case_type_id'], priority: settings['priority'],
      assignee: account.users.find_by(id: settings['assignee_id']), team: account.teams.find_by(id: settings['team_id'])
    )
    Support::CaseOwner.ensure!(ticket, asker)
  end

  def in_locale(&) = PortalCommunity::ChatCase.in_locale(@portal, &)

  # Solo lo de la empresa de la que se habla (docs/soporte_eficiente_plan.md F2).
  def messages = @messages ||= @chat.company_messages.reorder(:id).last(MESSAGES)

  # Lo último que preguntó que no sea el «sí» ni pedir a la persona: la pregunta más larga de las últimas.
  def topic
    asked = messages.select { |message| message.role == 'user' }.map { |message| message.content.squish } - [t(:yes)]
    asked.last(6).max_by(&:length).to_s.truncate(TITLE_MAX)
  end

  def who
    company = @user.account_users.find_by(account_id: @chat.support_account_id)&.account
    [@user.name, @user.email, company && "#{company.name} (##{company.id})"].compact_blank.join(' · ')
  end

  def full_chat = "#{t(:full_chat)}: #{@chat.team_url}"

  def transcript
    messages.map { |message| "**#{author(message)}:** #{message.content.to_s.squish.truncate(500)}" }.join("

")
  end

  def author(message)
    message.author_name.presence || (message.role == 'user' ? @user.name : @portal.chat_agent_name)
  end
end
