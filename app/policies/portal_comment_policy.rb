# Centro de ayuda · Comunidad (F2): quién modera los comentarios de un portal. El registro es el Portal.
# Igual que los artículos: administradores, miembros del portal o un rol con «knowledge_base_manage».
class PortalCommentPolicy < ApplicationPolicy
  def index? = moderator?
  def update? = moderator?

  private

  def moderator?
    return true if @account_user.administrator?
    return true if @account_user.try(:custom_role)&.permissions&.include?('knowledge_base_manage')

    @record.members.include?(@user)
  end
end
