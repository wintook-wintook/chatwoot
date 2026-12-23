# Soporte eficiente · F2 (docs/soporte_eficiente_plan.md §3, D2): cambiar de empresa escribiéndolo («cámbiame a Acme», «¿y en
# Acme?») o pegando una liga de otra de sus empresas. Dali pregunta con botones; el «sí» lo decide el código, no el modelo,
# y solo vale justo después de la pregunta (como PortalCommunity::HumanHandoff).
#   find(name)            → sus empresas que se llaman así (exacta o, si no hay, las que lo contienen)
#   offer(member)         → { ask:, choices: } «¿Cambio a Acme?»
#   reply(history, text)  → { content: } si dijo que no; { question: } si dijo que sí: ya cambió y falta contestar lo que
#                           preguntó antes; nil si es otra cosa (sigue el modelo)
class PortalCommunity::CompanyOffer
  SCOPE = 'portal_community.chat.company_offer'.freeze
  NAME_MIN = 3

  def initialize(portal:, chat:, user:, members:)
    @portal = portal
    @chat = chat
    @user = user
    @members = members
  end

  def others = @members.reject { |member| member.account_id == @chat.support_account_id }

  def find(name)
    wanted = name.to_s.squish.downcase
    exact = @members.select { |member| [member.account.name.to_s.squish, label(member)].any? { |text| text.downcase == wanted } }
    return exact if exact.any? || wanted.length < NAME_MIN

    @members.select { |member| member.account.name.to_s.downcase.include?(wanted) }
  end

  def offer(member) = { ask: t(:ask, company: label(member), current: current_name), choices: [yes(member), no] }

  def reply(history, text)
    last = history.last
    member = offered_in(last)
    return unless member

    answer = text.to_s.squish
    return { content: t(:declined, current: current_name) } if said?(answer, no, PortalCommunity::HumanHandoff::NO)

    accept(member, history, last) if said?(answer, yes(member), PortalCommunity::HumanHandoff::YES)
  end

  # Con dos empresas del mismo nombre, el número las distingue.
  def label(member)
    name = member.account.name.to_s.squish
    @members.many? { |other| other.account.name.to_s.squish.casecmp?(name) } ? "#{name} (##{member.account_id})" : name
  end

  private

  def t(key, **) = I18n.t("#{SCOPE}.#{key}", **)

  def yes(member) = t(:yes, company: label(member))

  def no = t(:no, current: current_name)

  def current_name = @members.find { |member| member.account_id == @chat.support_account_id }&.then { |member| label(member) }.to_s

  def said?(answer, button, words) = answer.casecmp?(button) || answer.match?(words)

  # Se busca entre las empresas de hoy: si ya no pertenece, el botón viejo no cambia nada.
  def offered_in(message)
    return unless message&.role == 'assistant'

    others.find { |member| message.choices.to_a.include?(yes(member)) }
  end

  # Desde la pregunta que esperaba (con «¿Cambio?» y el «sí») ya es de la otra empresa: así va en su caso y no en el de la anterior.
  def accept(member, history, asked)
    pending = history.reverse.find { |message| message.role == 'user' }
    PortalChat.transaction do
      PortalCommunity::CompanySwitch.new(portal: @portal, user: @user).switch!(@chat, member.account_id)
      @chat.messages.where(id: (pending || asked).id..).find_each { |message| message.update!(support_account_id: member.account_id) }
    end
    { question: pending&.content.to_s }
  end
end
