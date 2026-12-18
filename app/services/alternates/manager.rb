# frozen_string_literal: true

# Cuentas alternas — lo que hace el Administrador de la cuenta principal: crearlas, escoger quién entra y borrarlas.
#
#   manager = Alternates::Manager.new(principal, user)
#   manager.create!(name:, user_ids:)        → la alterna (copia los roles y los módulos de la principal)
#   manager.update!(alternate, name:, user_ids:)
#   manager.destroy!(alternate, confirm_name:)
class Alternates::Manager
  def initialize(principal, user)
    @principal = principal
    @user = user
  end

  def self.can_manage?(principal, user)
    principal.present? && user.present? && !principal.alternate? &&
      AccountUser.exists?(account_id: principal.id, user_id: user.id, role: :administrator)
  end

  # Las que ve en el selector: el Administrador, todas; los demás, solo las suyas.
  def list
    scope = @principal.alternate_accounts.order(:name)
    return scope if self.class.can_manage?(@principal, @user)

    scope.joins(:account_users).where(account_users: { user_id: @user.id })
  end

  def create!(name:, user_ids: [])
    authorize!
    raise Alternates::Error, I18n.t('alternates.errors.unconfirmed') unless @user.confirmed?

    alternate = nil
    Account.transaction do
      alternate = Account.create!(
        name: name.to_s.strip.presence || raise(Alternates::Error, I18n.t('alternates.errors.name')),
        locale: @principal.locale, parent_account: @principal, auto_resolve_duration: Alternates::AUTO_RESOLVE_DAYS,
        limits: { 'inboxes' => Alternates::INBOX_LIMIT, 'storage_gb' => Alternates::STORAGE_GB },
        custom_attributes: copied_attributes
      )
      copy_roles!(alternate)
      sync_members!(alternate, user_ids)
    end
    alternate
  end

  def update!(alternate, name: nil, user_ids: nil)
    authorize!(alternate)
    alternate.update!(name: name.to_s.strip) if name.present?
    sync_members!(alternate, user_ids) unless user_ids.nil?
    alternate
  end

  def destroy!(alternate, confirm_name:)
    authorize!(alternate)
    raise Alternates::Error, I18n.t('alternates.errors.confirm_name') unless confirm_name.to_s.strip.casecmp?(alternate.name.strip)

    Rails.logger.info("[Alternates] #{@user.id} borra la cuenta alterna #{alternate.id} «#{alternate.name}» de #{@principal.id}")
    DeleteObjectJob.perform_later(alternate)
  end

  private

  def authorize!(alternate = nil)
    raise Alternates::Error, I18n.t('alternates.errors.forbidden') unless self.class.can_manage?(@principal, @user)
    raise Alternates::Error, I18n.t('alternates.errors.forbidden') if alternate && alternate.parent_account_id != @principal.id
  end

  # Módulos y sector de la principal (sin los códigos de activación); sin la IA de cortesía propia: usa la de la
  # principal (Kontrolya::AiTrial).
  def copied_attributes
    kontrolya = @principal.custom_attributes.to_h[Kontrolya::Capabilities::KEY].to_h.deep_dup.except('module_codes')
    attrs = { Alternates::KEY => { 'created_by' => @user.id, 'created_at' => Time.current.iso8601 } }
    attrs[Kontrolya::Capabilities::KEY] = kontrolya if kontrolya.present?
    attrs
  end

  # Los roles como están en la principal (para probar los mismos).
  def copy_roles!(alternate)
    source = AccessRole.for_account(@principal).index_by(&:key)
    AccessRole.for_account(alternate).each do |role|
      original = source[role.key]
      role.update!(areas: original.areas, actions: original.actions) if original
    end
  end

  # Quién entra: el Administrador que la crea siempre; los demás solo si son usuarios de la principal. Entran con el
  # rol que tienen en la principal hasta que escojan otro.
  def sync_members!(alternate, user_ids)
    principal_users = @principal.account_users.includes(:access_role).index_by(&:user_id)
    wanted = (Array(user_ids).map(&:to_i) & principal_users.keys) | [@user.id]
    Alternates::Membership.allow do
      alternate.account_users.where.not(user_id: wanted).destroy_all
      (wanted - alternate.account_users.pluck(:user_id)).each do |user_id|
        add_member!(alternate, principal_users[user_id])
      end
    end
  end

  def add_member!(alternate, source)
    role = if source.administrator?
             { role: :administrator }
           else
             key = source.access_role&.key || AccessRole::DEFAULT_KEY
             { role: :agent, access_role: alternate.access_roles.find_by(key: key) }
           end
    alternate.account_users.create!(user_id: source.user_id, inviter_id: @user.id, **role)
  end
end
