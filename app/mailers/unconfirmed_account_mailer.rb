# frozen_string_literal: true

# Limpieza de cuentas sin confirmar (2026-12-04): al día 5 se le avisa a quien se registró desde fuera y no ha
# confirmado su correo que su cuenta se borra al día 7 (Accounts::UnconfirmedCleanupJob).
class UnconfirmedAccountMailer < ApplicationMailer
  def warning
    @user = params[:user]
    @account = params[:account]
    @days_left = params[:days_left]
    @user.send(:generate_confirmation_token!) if @user.confirmation_token.blank?
    @token = @user.confirmation_token
    mail(to: @user.email, subject: "Confirma tu correo: tu cuenta «#{@account.name}» se borrará en #{@days_left} días")
  end
end
