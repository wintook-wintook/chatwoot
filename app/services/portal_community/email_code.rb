# Centro de ayuda · Comunidad (F1, D1). Confirma el correo de un visitante de un portal de cliente
# con un código de 6 dígitos. Vive en Redis: 15 minutos, 3 envíos por correo y 5 intentos por código.
class PortalCommunity::EmailCode
  TTL = 15.minutes
  MAX_SENDS = 3
  MAX_ATTEMPTS = 5
  EMAIL_FORMAT = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/

  def initialize(portal, email)
    @portal = portal
    @email = email.to_s.strip.downcase
  end

  def valid_email? = @email.length <= 120 && @email.match?(EMAIL_FORMAT)

  # :sent, :invalid_email o :too_many
  def deliver(name)
    return :invalid_email unless valid_email?
    return :too_many if bump(sends_key) > MAX_SENDS

    code = format('%06d', SecureRandom.random_number(1_000_000))
    Redis::Alfred.set(code_key, code, ex: TTL.to_i)
    Redis::Alfred.delete(attempts_key)
    PortalCommunityMailer.with(account: @portal.account, portal: @portal, email: @email, name: name, code: code)
                         .verification_code.deliver_later
    :sent
  end

  # :ok, :wrong, :expired o :too_many
  def verify(code)
    saved = Redis::Alfred.get(code_key)
    return :expired if saved.blank?
    return :too_many if bump(attempts_key) > MAX_ATTEMPTS
    return :wrong unless ActiveSupport::SecurityUtils.secure_compare(saved, code.to_s.gsub(/\D/, ''))

    Redis::Alfred.delete(code_key)
    Redis::Alfred.delete(attempts_key)
    :ok
  end

  private

  def bump(key)
    Redis::Alfred.set(key, 0, nx: true, ex: TTL.to_i)
    Redis::Alfred.incr(key)
  end

  def base = "portal_community:#{@portal.id}:#{Digest::SHA256.hexdigest(@email)[0, 24]}"
  def code_key = "#{base}:code"
  def sends_key = "#{base}:sends"
  def attempts_key = "#{base}:attempts"
end
