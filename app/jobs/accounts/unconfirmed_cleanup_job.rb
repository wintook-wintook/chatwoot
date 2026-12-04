# frozen_string_literal: true

# Limpieza de cuentas sin confirmar (2026-12-04, una vez al día). Solo toca las cuentas que alguien registró desde
# fuera (página de registro, sin sesión: custom_attributes['self_signup_at']) y en las que NINGÚN usuario ha
# confirmado su correo:
#   - día 5: le avisa por correo a sus usuarios sin confirmar (una sola vez) que se borra en 2 días;
#   - día 7: la borra (como el súper administrador: DeleteObjectJob) y a sus usuarios que no tienen otra cuenta.
# Las que creas estando dentro (tu usuario ya está confirmado) o desde el súper administrador nunca se tocan.
class Accounts::UnconfirmedCleanupJob < ApplicationJob
  queue_as :scheduled_jobs

  WARN_AFTER = 5.days
  DELETE_AFTER = 7.days

  def perform
    candidates.find_each do |account|
      users = account.users.to_a
      next if users.empty? || users.any?(&:confirmed?)

      age = Time.current - account.created_at
      if age >= DELETE_AFTER
        delete!(account, users)
      elsif age >= WARN_AFTER
        warn!(account, users)
      end
    end
  end

  private

  def candidates = Account.where("custom_attributes ? 'self_signup_at'")

  def warn!(account, users)
    return if account.custom_attributes['unconfirmed_warned_at'].present?

    days_left = ((DELETE_AFTER - (Time.current - account.created_at)) / 1.day).ceil.clamp(1, 2)
    users.each do |user|
      UnconfirmedAccountMailer.with(user: user, account: account, days_left: days_left).warning.deliver_later
    end
    account.update_columns(custom_attributes: account.custom_attributes.merge('unconfirmed_warned_at' => Time.current.iso8601)) # rubocop:disable Rails/SkipsModelValidations
  end

  def delete!(account, users)
    emails = users.map(&:email).join(', ')
    Rails.logger.info("[UnconfirmedCleanup] se borra la cuenta #{account.id} «#{account.name}» (registro sin confirmar: #{emails})")
    DeleteObjectJob.perform_now(account)
    users.each { |user| user.reload.destroy! if user.accounts.none? }
  end
end
