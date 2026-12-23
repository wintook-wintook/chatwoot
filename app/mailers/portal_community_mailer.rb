# frozen_string_literal: true

# Centro de ayuda · Comunidad (F1, D1): código para confirmar el correo de quien comenta en un portal de cliente.
class PortalCommunityMailer < ApplicationMailer
  def verification_code
    @portal = params[:portal]
    @name = params[:name]
    @code = params[:code]
    I18n.with_locale(@portal.default_locale.to_s.split('_').first.presence || I18n.default_locale) do
      mail(to: params[:email], subject: I18n.t('portal_community.mail.subject', portal: @portal.name, code: @code))
    end
  end
end
