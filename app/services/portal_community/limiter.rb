# Centro de ayuda · Comunidad (F1): límite sencillo por llave en Redis (contra spam y abuso).
module PortalCommunity::Limiter
  # true si con esta vez se pasa de `max` dentro de `period`.
  def self.exceeded?(key, max:, period:)
    full = "portal_community:limit:#{key}"
    Redis::Alfred.set(full, 0, nx: true, ex: period.to_i) # la caducidad corre desde la primera vez
    Redis::Alfred.incr(full) > max
  end
end
