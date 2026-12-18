# frozen_string_literal: true

# Cuentas alternas (2026-12-18): a los 30 días sin que nadie entre se avisa a los Administradores de la principal (y a
# quien la creó) que se borra a los 45 (Alternates::SweepJob).
class AlternateAccountMailer < ApplicationMailer
  def warning
    @user = params[:user]
    @account = params[:account]
    @days_left = params[:days_left]
    @idle_days = params[:idle_days]
    @parent_name = @account.parent_account&.name.to_s
    I18n.with_locale(@account.locale.presence || I18n.default_locale) do
      mail(to: @user.email, subject: I18n.t('alternates.mailer.warning_subject', name: @account.name, days: @days_left))
    end
  end
end
