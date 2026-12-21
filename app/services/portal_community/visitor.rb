# Centro de ayuda · Comunidad (F1, D1). ¿Quién está viendo el artículo?
# - Portal de Dali: solo usuarios con sesión en el panel (la cookie cw_d_session_info del mismo dominio).
# - Portales de clientes: nombre y correo confirmados con un código (cookie firmada por portal).
class PortalCommunity::Visitor
  SESSION_COOKIE = 'cw_d_session_info'.freeze
  EMAIL_COOKIE_TTL = 90.days

  attr_reader :name, :email, :user_id

  def self.email_cookie_key(portal) = "hc_community_#{portal.id}"

  # Devuelve el visitante identificado o nil.
  def self.from_request(portal, cookies)
    portal.dali_portal? ? from_panel_session(cookies) : from_email_cookie(portal, cookies)
  end

  def self.from_panel_session(cookies)
    data = JSON.parse(cookies[SESSION_COOKIE].to_s)
    user = User.find_by(uid: data['uid'].to_s) if data['uid'].present?
    return unless user&.valid_token?(data['access-token'].to_s, data['client'].to_s)

    new(name: user.name.presence || user.display_name, email: user.email, user_id: user.id)
  rescue JSON::ParserError, TypeError
    nil
  end

  def self.from_email_cookie(portal, cookies)
    data = cookies.signed[email_cookie_key(portal)]
    return unless data.is_a?(Hash) && data['email'].present? && data['name'].present?

    new(name: data['name'], email: data['email'])
  end

  def self.remember_email(portal, cookies, name:, email:)
    cookies.signed[email_cookie_key(portal)] = {
      value: { 'name' => name, 'email' => email }, expires: EMAIL_COOKIE_TTL.from_now, httponly: true
    }
  end

  # F3: quién vota. Identificado → su llave; si no, una cookie firmada anónima (se crea con create: true).
  VOTER_COOKIE = 'hc_voter'.freeze
  VOTER_COOKIE_TTL = 2.years

  def self.voter_key(visitor, cookies, create: false)
    return visitor.key if visitor

    anon = cookies.signed[VOTER_COOKIE].to_s
    if anon.blank? && create
      anon = SecureRandom.uuid
      cookies.signed[VOTER_COOKIE] = { value: anon, expires: VOTER_COOKIE_TTL.from_now, httponly: true }
    end
    anon.present? ? "a#{anon}" : nil
  end

  def initialize(name:, email:, user_id: nil)
    @name = name.to_s.squish
    @email = email.to_s.strip.downcase
    @user_id = user_id
  end

  # Llave para los límites por persona.
  def key = user_id ? "u#{user_id}" : "e#{Digest::SHA256.hexdigest(email)[0, 16]}"
end
