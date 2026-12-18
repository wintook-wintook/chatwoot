# frozen_string_literal: true

# Cuentas alternas — quién puede estar en una alterna y con qué rol.
#
#   Alternates::Membership.allow { ... }     solo dentro de esto se agregan usuarios a una alterna (Manager): en la
#                                             alterna nadie invita, ni su Administrador
#   Alternates::Membership.enter!(alternate, user, role_key)   el rol con que entra
#   Alternates::Membership.leave_principal!(account_user)      quien sale de la principal sale de sus alternas
module Alternates::Membership
  thread_mattr_accessor :allowed

  module_function

  def allow
    previous = allowed
    self.allowed = true
    yield
  ensure
    self.allowed = previous
  end

  def allowed? = allowed == true

  def enter!(alternate, user, role_key)
    account_user = alternate.account_users.find_by(user_id: user.id)
    raise Alternates::Error, I18n.t('alternates.errors.forbidden') unless account_user && alternate.parent_account_id

    keys = Alternates.role_keys(principal_admin: Alternates.principal_admin?(alternate, user))
    role_key = role_key.to_s
    raise Alternates::Error, I18n.t('alternates.errors.role') unless keys.include?(role_key)

    attrs = if role_key == Alternates::ADMIN_ROLE
              { role: :administrator, access_role: nil }
            else
              { role: :agent, access_role: AccessRole.for_account(alternate).find { |role| role.key == role_key } }
            end
    account_user.update!(attrs)
    Alternates.touch!(alternate)
    account_user
  end

  def leave_principal!(account_user)
    alternate_ids = Account.where(parent_account_id: account_user.account_id).select(:id)
    allow { AccountUser.where(account_id: alternate_ids, user_id: account_user.user_id).destroy_all }
  end
end
