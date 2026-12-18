# frozen_string_literal: true

# Campaña con IA — Generar citas por CORREO (2026-12-15): el correo lleva tres botones al final para que el cliente
# conteste con un clic (casi nadie contesta un correo):
#   book    «Agendar mi cita»  → la página de reservas del tipo de cita (Agenda avanzada); al reservar, la campaña la
#                                cuenta como cita (CampaignSellerOutcomes#booked) y ya no le escribe
#   doubts  «Tengo dudas»      → una página corta (su WhatsApp y su duda, opcionales); al enviarla, la conversación del
#                                correo pasa a una persona (escalamiento de la bandeja) y la campaña se detiene
#   no      «No me interesa»   → una página: «Por ahora no» (solo deja esta campaña: future_yes) o «No quiero recibir
#                                más correos» (la baja de todo que ya existe)
# Abrir la liga solo marca (los antivirus abren las ligas solos): lo que cambia algo pide un clic en la página (POST).
# Contestar el correo sigue funcionando igual. Campañas de antes: sin brief['email_choices'] → sin botones.
#
#   brief['email_choices'] = { 'book' => true, 'doubts' => true, 'no' => true,
#                              'texts' => { 'book' => '…' }, 'user_id' => n, 'team_id' => n }  (a quién van las dudas)
#   Public::CampaignChoicesController: GET/POST /respuesta/:choice/:token
#   Lo que pasa al contestar en la página o al reservar: TrackingCampaigns::EmailChoiceAnswers
module TrackingCampaigns::EmailChoices
  CHOICES = %w[book doubts no].freeze
  PATHS = { 'book' => 'agendar', 'doubts' => 'dudas', 'no' => 'no' }.freeze
  TOKEN = /\A([0-9a-z]+)-(\h{12})\z/
  MAX_TEXT = 40
  MAX_QUESTION = 1000

  module_function

  # Lo que guarda la campaña. Sin la llave (campañas de antes) → nil: sin botones.
  def sanitize(raw)
    return nil unless raw.is_a?(Hash)

    raw = raw.deep_stringify_keys
    texts = raw['texts'].to_h.slice(*CHOICES).transform_values { |v| v.to_s.squish.first(MAX_TEXT) }.compact_blank
    CHOICES.index_with { |c| ActiveModel::Type::Boolean.new.cast(raw[c]) || false }
           .merge('texts' => texts.presence, 'user_id' => raw['user_id'].presence&.to_i, 'team_id' => raw['team_id'].presence&.to_i).compact
  end

  def settings(campaign) = campaign&.brief.to_h['email_choices'].to_h

  # Solo Generar citas por correo.
  def applies?(campaign) = campaign&.motor2? && campaign.brief.to_h['kind'] == 'appointments' && campaign.inbox&.email?

  def on?(campaign, choice)
    return false unless applies?(campaign) && settings(campaign)[choice] == true
    return book_url(campaign).present? if choice == 'book'

    true
  end

  # El texto que escribió la empresa o el de fábrica, en el idioma de la cuenta (el correo sale desde un job).
  def text(campaign, choice)
    settings(campaign).dig('texts', choice).presence ||
      I18n.t("campaign_choices.buttons.#{choice}", locale: campaign.account.locale.presence || I18n.default_locale)
  end

  # El tipo de cita de la campaña (el de su agente) y su página de reservas, si es pública y la cuenta tiene Agenda avanzada.
  def appointment_type(campaign)
    template = campaign&.tracking_template
    template && Booking::AgentSettings.type_for(template.motor2, campaign.account)
  end

  def book_url(campaign)
    type = appointment_type(campaign)
    return unless type&.public && campaign.account.capability?(:booking_pro) && host.present?

    "#{host}#{type.public_path}"
  end

  # Los botones al final del correo, cada uno en su párrafo (TrackingCampaigns::EmailButtons los pinta; «No me interesa»
  # va discreto).
  def append(campaign, tracking, text)
    buttons = CHOICES.select { |c| on?(campaign, c) }
    return text if buttons.empty? || host.blank?

    "#{text}\n\n#{buttons.map { |c| "[#{text(campaign, c).delete('[]')}](#{url(tracking, c)})" }.join("\n\n")}"
  end

  def url(tracking, choice) = "#{host}/respuesta/#{PATHS.fetch(choice)}/#{token(tracking)}"

  def choice_for(path) = PATHS.key(path.to_s)

  def token(tracking) = "#{tracking.id.to_s(36)}-#{digest(tracking.id)}"

  # El seguimiento del token, o nil.
  def read(token)
    match = TOKEN.match(token.to_s)
    return nil unless match

    id = match[1].to_i(36)
    ActiveSupport::SecurityUtils.secure_compare(match[2], digest(id)) ? ContactTracking.find_by(id: id) : nil
  end

  def digest(id) = OpenSSL::HMAC.hexdigest('SHA256', Rails.application.secret_key_base, "campaign_choice:#{id}").first(12)

  def host = ENV.fetch('FRONTEND_URL', '').chomp('/')

  # Abrió la liga: el clic se cuenta (y «Quiso agendar»); no cambia nada más.
  def opened!(tracking, choice)
    TrackingCampaignClick.create!(account_id: tracking.account_id, tracking_campaign_id: tracking.tracking_campaign_id,
                                  contact_tracking_id: tracking.id, contact_id: tracking.contact_id,
                                  url: url(tracking, choice), created_at: Time.current)
    ProspectLists.promote!(tracking.contact)
    # «Quiso agendar» cuenta con el clic; dudas y no cuentan hasta que manda la página.
    mark!(tracking, 'book') if choice == 'book' && !answered?(tracking)
  rescue StandardError => e
    Rails.logger.warn("[EmailChoices] #{e.class}: #{e.message}")
  end

  # Ya contestó en la página (dudas, ahora no, baja) o ya agendó.
  def answered?(tracking) = %w[doubts not_now unsubscribe booked].include?(tracking.motor2_state.to_h['email_choice'])

  def mark!(tracking, value)
    state = tracking.motor2_state.to_h.merge('email_choice' => value, 'email_choice_at' => Time.current.iso8601)
    tracking.update_columns(motor2_state: state, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end
end
