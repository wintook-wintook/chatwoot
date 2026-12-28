# Dali Soporte por canales · C1 (docs/dali_soporte_canales_plan.md §3, D16): vincula a quien escribe por un canal con su usuario.
#   PortalCommunity::ChannelLinker.issue(user)              → 'DALI ABCD-2345' o nil (pidió demasiados)
#   PortalCommunity::ChannelLinker.code_in(texto)           → el código si el mensaje es eso y nada más; si no, nil
#   PortalCommunity::ChannelLinker.new(contact_inbox).redeem(codigo) → :ok, :wrong, :too_many, :group o :channel
# El código solo lo saca quien ya entró con su sesión: 8 caracteres, 10 minutos, un solo uso y uno a la vez por persona.
# En Redis se guarda su huella, nunca el código.
class PortalCommunity::ChannelLinker
  TTL = 10.minutes
  CODES_PER_HOUR = 10
  MAX_WRONG = 5
  WAIT = 1.hour
  LETTERS = '23456789ABCDEFGHJKMNPQRSTUVWXYZ'.chars.freeze # sin 0/O ni 1/I/L
  FORMAT = /\A\s*dali[\s-]+([2-9A-Z]{4})\s*-\s*([2-9A-Z]{4})\s*\z/i
  BASE = 'portal_community:channel_link'.freeze

  class << self
    # Interruptor mientras no se pueda activar una bandeja (C4); apagado, la pantalla no ofrece vincular.
    def enabled?(portal) = portal.dali_portal? && ENV['DALI_SOPORTE_CANALES'] == 'true'

    def issue(user)
      return if PortalCommunity::Limiter.exceeded?("channel_code:#{user.id}", max: CODES_PER_HOUR, period: 1.hour)

      code = Array.new(8) { LETTERS.sample(random: SecureRandom) }.join
      previous = Redis::Alfred.get(user_key(user.id))
      Redis::Alfred.delete(code_key(previous)) if previous.present?
      Redis::Alfred.set(code_key(digest(code)), user.id, ex: TTL.to_i)
      Redis::Alfred.set(user_key(user.id), digest(code), ex: TTL.to_i)
      "DALI #{code[0, 4]}-#{code[4, 4]}"
    end

    def code_in(text) = text.to_s.match(FORMAT)&.captures&.join&.upcase

    # Se gasta al leerlo: si llegan dos a la vez, DEL solo le dice «1» a uno.
    def spend(code)
      key = code_key(digest(code))
      user_id = Redis::Alfred.get(key)
      user_id if user_id.present? && Redis::Alfred.delete(key) == 1
    end

    private

    def digest(code) = Digest::SHA256.hexdigest(code.to_s.upcase)
    def code_key(digest) = "#{BASE}:code:#{digest}"
    def user_key(user_id) = "#{BASE}:user:#{user_id}"
  end

  def initialize(contact_inbox)
    @contact_inbox = contact_inbox
  end

  def redeem(code)
    return :channel if SupportChannelLink.channel_name(@contact_inbox.inbox).nil?
    return burn(code) if SupportChannelLink.group?(@contact_inbox)
    return :too_many if Redis::Alfred.get(wrong_key).to_i >= MAX_WRONG

    user = User.find_by(id: self.class.spend(code))
    return wrong unless user&.account_users&.exists?

    link!(user)
    Redis::Alfred.delete(wrong_key)
    :ok
  end

  private

  # Lo vio todo el grupo: ya no sirve.
  def burn(code)
    self.class.spend(code)
    :group
  end

  def wrong
    Redis::Alfred.set(wrong_key, 0, nx: true, ex: WAIT.to_i)
    Redis::Alfred.incr(wrong_key)
    :wrong
  end

  def wrong_key = "#{BASE}:wrong:#{@contact_inbox.id}"

  # Uno vigente por contacto del canal: el nuevo reemplaza al anterior.
  def link!(user)
    @contact_inbox.with_lock do
      SupportChannelLink.where(contact_inbox_id: @contact_inbox.id, revoked_at: nil).find_each(&:revoke!)
      SupportChannelLink.create!(contact_inbox: @contact_inbox, user: user, source_id: @contact_inbox.source_id, last_used_at: Time.current)
    end
  end
end
