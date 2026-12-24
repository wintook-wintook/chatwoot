# Soporte eficiente · F1 (docs/soporte_eficiente_plan.md §3): de qué empresa se habla en una plática del chat de Dali.
#   CompanySwitch.members(user)      sus empresas activas (AccountUser), por nombre
#   CompanySwitch.new(portal:, user:)
#     .switch!(chat, account_id)     cambia; NotAllowed si no es suya o está suspendida. Suelta la revisión abierta y la
#                                    pregunta en espera: eran de la otra empresa
#     .refresh!(chat)                si ya no pertenece a la empresa de la plática, la suelta (se llama en cada petición)
#     .last_used_id                  D3: la de su última plática, para empezar la siguiente
#     .options(chat)                 lo que pinta el selector: { current:, options: [{ id:, name:, role: }] }
class PortalCommunity::CompanySwitch
  class NotAllowed < StandardError; end

  def self.members(user)
    user.account_users.includes(:account, :access_role).to_a
        .select { |member| member.account&.active? }.sort_by { |member| member.account.name.to_s }
  end

  def initialize(portal:, user:)
    @portal = portal
    @user = user
  end

  def members = @members ||= self.class.members(@user)

  def switch!(chat, account_id)
    member = members.find { |item| item.account_id == account_id.to_i }
    raise NotAllowed unless member

    point_to(chat, member.account_id) if chat.support_account_id != member.account_id
    member
  end

  def refresh!(chat)
    point_to(chat, nil) if chat.support_account_id && members.none? { |member| member.account_id == chat.support_account_id }
  end

  def last_used_id
    ids = members.map(&:account_id)
    @portal.portal_chats.where(user_id: @user.id, support_account_id: ids).order(updated_at: :desc).pick(:support_account_id)
  end

  def options(chat)
    current = chat ? chat.support_account_id : last_used_id
    { current: current || (members.first.account_id if members.one?),
      options: members.map { |member| { id: member.account_id, name: member.account.name, role: role_name(member) } } }
  end

  private

  def point_to(chat, account_id)
    chat.update!(support_account_id: account_id, support_session: nil, support_problem: nil)
  end

  # El nombre del rol como en Ajustes › Agentes (igual que Support::AccountFacts).
  def role_name(member)
    Support::Checks::Permissions.new(account: member.account, user: @user, grant: Access::Grant.for(member)).send(:role_name)
  end
end
