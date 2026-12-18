# frozen_string_literal: true

# Campaña con IA — «Enviar prueba» de un correo de Generar citas: los botones del correo (TrackingCampaigns::EmailChoices)
# como están en la pantalla (sin guardar), para verlos en la bandeja de quien la arma:
#   «Agendar mi cita» → la página de reservas de verdad (lo que se reserve ahí es una cita real)
#   «Tengo dudas» / «No me interesa» → sus páginas en modo prueba (/respuesta/…/p…): se ven igual y no guardan nada
module TrackingCampaigns::EmailChoicesDemo
  TOKEN = /\Ap([0-9a-z]+)-(\h{12})\z/

  module_function

  # choices: brief.email_choices de la pantalla · type_id: el tipo de cita elegido en «Cuando le interesa».
  def append(account, text, choices, type_id)
    choices = TrackingCampaigns::EmailChoices.sanitize(choices) || {}
    book = book_url(account, type_id)
    buttons = TrackingCampaigns::EmailChoices::CHOICES.filter_map { |c| button(account, choices, c, book) }
    buttons.empty? ? text : "#{text}\n\n#{buttons.join("\n\n")}"
  end

  def button(account, choices, choice, book)
    link = choice == 'book' ? book : url(account, choice)
    return unless choices[choice] == true && link.present? && host.present?

    "[#{label(account, choices, choice).delete('[]')}](#{link})"
  end

  def label(account, choices, choice)
    choices.dig('texts', choice).presence ||
      I18n.t("campaign_choices.buttons.#{choice}", locale: account.locale.presence || I18n.default_locale)
  end

  def book_url(account, type_id)
    type = type_id.present? ? AppointmentType.active.find_by(account_id: account.id, id: type_id) : nil
    "#{host}#{type.public_path}" if type&.public && account.capability?(:booking_pro) && host.present?
  end

  def url(account, choice) = "#{host}/respuesta/#{TrackingCampaigns::EmailChoices::PATHS.fetch(choice)}/#{token(account)}"

  def token(account) = "p#{account.id.to_s(36)}-#{digest(account.id)}"

  # La cuenta del token de prueba, o nil.
  def read(token)
    match = TOKEN.match(token.to_s)
    return nil unless match

    id = match[1].to_i(36)
    ActiveSupport::SecurityUtils.secure_compare(match[2], digest(id)) ? Account.find_by(id: id) : nil
  end

  def digest(id) = OpenSSL::HMAC.hexdigest('SHA256', Rails.application.secret_key_base, "campaign_choice_demo:#{id}").first(12)

  def host = TrackingCampaigns::EmailChoices.host
end
