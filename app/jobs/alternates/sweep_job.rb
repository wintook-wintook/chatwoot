# frozen_string_literal: true

# Cuentas alternas sin uso (2026-12-18, una vez al día):
#   - 30 días sin que nadie entre: aviso por correo (una vez) a los Administradores de la principal y a quien la creó;
#   - 45 días: se borra (DeleteObjectJob, como las demás cuentas).
# Si alguien entra después del aviso, el aviso se quita (Alternates.touch!) y vuelve a contar desde ahí.
# Las alternas que se quedaron sin principal (se borró la principal) se borran también.
class Alternates::SweepJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Account.where("parent_account_id IS NOT NULL OR custom_attributes ? 'alternate'").find_each do |account|
      next unless account.alternate?
      next delete!(account, 'sin principal') if account.parent_account.nil?

      idle = Time.current - Alternates.last_used_at(account)
      if idle >= Alternates::DELETE_AFTER
        delete!(account, "#{(idle / 1.day).floor} días sin uso")
      elsif idle >= Alternates::WARN_AFTER
        warn!(account, idle)
      end
    end
  end

  private

  def warn!(account, idle)
    data = Alternates.meta(account)
    return if data['warned_at'].present?

    days_left = ((Alternates::DELETE_AFTER - idle) / 1.day).ceil.clamp(1, 15)
    recipients(account).each do |user|
      AlternateAccountMailer.with(user: user, account: account, days_left: days_left, idle_days: (idle / 1.day).floor).warning.deliver_later
    end
    attrs = account.custom_attributes.to_h.merge(Alternates::KEY => data.merge('warned_at' => Time.current.iso8601))
    account.update_columns(custom_attributes: attrs) # rubocop:disable Rails/SkipsModelValidations
  end

  def recipients(account)
    admins = account.parent_account.administrators.to_a
    creator = User.find_by(id: Alternates.meta(account)['created_by'])
    (admins + [creator]).compact.uniq(&:id)
  end

  def delete!(account, reason)
    Rails.logger.info("[Alternates] se borra la cuenta alterna #{account.id} «#{account.name}» (#{reason})")
    DeleteObjectJob.perform_later(account)
  end
end
