# ¿El rol de quien pregunta entra a lo que explica una guía? (23/12/2026) El chat de Dali daba los pasos de «conectar un
# correo» a un vendedor, que no entra a Ajustes. La guía NO se esconde (el portal es público y sin ella contestaría «no
# lo sé»): se contesta y el sistema, no el modelo, agrega el aviso.
#
#   GuideAccess.new(members)   members: [AccountUser] de la empresa elegida, o todas las suyas si aún no elige
#     .status(article)         → :full | :view (solo consulta) | :none | :depends (cambia según la empresa)
#     .notice(articles)        → el aviso para una respuesta que cita esos artículos; nil si no hace falta
#   GuideAccess.who(content)   → el texto de su sección «Quién puede» (lo que es solo del Administrador), o nil
#
# Las áreas son las de la guía (meta.areas) y los niveles los del rol en ESA empresa (Access::Grant). Una guía sin
# áreas es de todos.
class PortalCommunity::GuideAccess
  WHO = /^\#{2,3} Quién puede[^\n]*\n(.*?)(?=^\#{2,3} |\z)/m
  WHO_MAX = 1_200
  SCOPE = 'portal_community.chat.access'.freeze

  def self.who(content) = content.to_s[WHO, 1].to_s.strip.truncate(WHO_MAX).presence

  # Las empresas con cuyo rol se avisa en una plática: la elegida o, si aún no elige, todas las suyas.
  def self.for_chat(chat, user)
    members = user.account_users.includes(:account).select { |member| member.account&.active? }
    new(members.select { |member| member.account_id == chat.support_account_id }.presence || members)
  end

  def initialize(members)
    @members = Array(members)
  end

  def status(article)
    areas = areas_of(article)
    return :full if areas.empty? || grants.empty?

    found = grants.map { |grant| level(grant, areas) }.uniq
    return found.first if found.one?

    found.include?(:none) ? :depends : :full
  end

  # Si alguna de las guías citadas sí es suya, no hay aviso; si no, el de la primera.
  def notice(articles)
    return if articles.empty? || articles.any? { |article| status(article) == :full }

    article = articles.first
    # Ajustes y casi todo Catálogos son del Administrador: no se nombra el área (la guía puede ser de cualquiera de los dos)
    key = areas_of(article) == ['settings'] ? "settings_#{status(article)}" : status(article)
    I18n.t("#{SCOPE}.#{key}", areas: names(article))
  end

  private

  def grants = (@grants ||= @members.map { |member| Access::Grant.for(member) })

  def areas_of(article) = Array(article.meta.to_h['areas']).map(&:to_s) & AccessRole::AREAS

  # Informes solo se consulta: con «Ve todo (sin cambiar)» ya se tiene todo lo que explica la guía.
  def level(grant, areas)
    allowed = areas.select { |area| grant.allowed?(area) }
    return :none if allowed.empty?

    allowed.any? { |area| area == 'reports' || grant.writable?(area) } ? :full : :view
  end

  # Si la guía es de Ajustes y de otra área, se nombra la otra: a Ajustes no entra ningún otro rol.
  def names(article)
    areas = areas_of(article)
    areas -= ['settings'] if areas.many?
    connector = I18n.t("#{SCOPE}.or")
    areas.map { |area| I18n.t("#{SCOPE}.areas.#{area}") }.to_sentence(two_words_connector: connector, last_word_connector: connector)
  end
end
