# frozen_string_literal: true

# Novedades (2026-12-16): no son algo aparte, son las lecciones y pasos de Mi capacitación que traen `news:`
# (config/academy/modules.yml) de una versión (Academy::Versions). La pestaña «Novedades» solo las filtra.
#   - Cada quien ve solo las de su rol y sus módulos (Academy::Catalog.for → Academy::Reach).
#   - Es novedad para él si la versión es posterior al día en que se creó su cuenta (las cuentas nuevas empiezan
#     limpias) y no la ha visto: «Ya lo vi», leer la lección o, si es un paso nuevo, haberlo terminado.
#   - «Cambió» (kind changed) vuelve a salir aunque ya hubiera hecho el paso, hasta que lo vea.
#   - Las correcciones de cada versión solo las ve el Administrador.
# Lo visto se guarda en users.ui_settings['academy_news_seen'] = { 'modulo/paso' => 'versión' }.
#
#   Academy::News.new(account:, user:, grant:).call  → { version:, pending:, important: [...], versions: [...] }
#   Academy::News.new(...).seen!(module_key, step_key) / seen_all!
class Academy::News
  SETTING = 'academy_news_seen'

  def initialize(account:, user:, grant:)
    @account = account
    @user = user
    @grant = grant
  end

  def call
    pending = items.reject { |item| item[:seen] }
    { version: Academy::Versions.current&.version, pending: pending.size,
      important: pending.select { |item| item[:important] }, versions: versions_json }
  end

  # Solo lo que ve: un paso de otro rol no se marca.
  def seen!(module_key, step_key)
    item = items.find { |i| i[:module_key] == module_key.to_s && i[:step_key] == step_key.to_s }
    return false unless item

    save_seen(item[:key] => item[:version])
    true
  end

  def seen_all!
    save_seen(items.reject { |i| i[:seen] }.to_h { |i| [i[:key], i[:version]] })
  end

  # Al leer una lección (Academy::Board#start) su novedad queda vista.
  def self.mark_read(user, mod, step)
    return unless step.news

    seen = user.ui_settings.to_h[SETTING].to_h
    user.update!(ui_settings: user.ui_settings.to_h.merge(SETTING => seen.merge("#{mod.key}/#{step.key}" => step.news['version'].to_s)))
  end

  def items
    @items ||= Academy::Catalog.for(@grant, @account).flat_map do |mod|
      mod.steps.filter_map { |step| item(mod, step) if step.news && Academy::Versions.find(step.news['version']) }
    end
  end

  private

  def versions_json
    by_version = items.group_by { |i| i[:version] }
    Academy::Versions.all.filter_map do |v|
      list = by_version[v.version] || []
      corrections = @grant.admin? ? v.corrections : []
      next if list.empty? && corrections.empty?

      { version: v.version, date: v.date, summary: v.summary, items: list, corrections: corrections }
    end
  end

  def item(mod, step)
    news = step.news
    version = news['version'].to_s
    key = "#{mod.key}/#{step.key}"
    { key: key, module_key: mod.key, module_title: mod.title, tab: mod.tab, step_key: step.key, step_kind: step.kind,
      title: step.title, text: news['text'], kind: news['kind'], version: version, important: news['important'] == true,
      path: path_for(step), seen: seen?(key, version, news['kind']) }.compact
  end

  def seen?(key, version, kind)
    v = Academy::Versions.find(version)
    return true if v.date <= @account.created_at.to_date # de antes de su cuenta: ya es parte de lo que hay
    return true if seen_map[key].to_s >= version
    return false if kind == 'changed'

    done_keys.include?(key)
  end

  def path_for(step)
    page = step.screen.presence || step.page.presence
    return nil if page.nil? || Academy::Catalog::PRACTICE_PAGES.include?(page)

    Assistant::Pages::SCREENS.dig(page, 'path')
  end

  def seen_map = @user.ui_settings.to_h[SETTING].to_h

  def done_keys
    @done_keys ||= AcademyProgress.where(account_id: @account.id, user_id: @user.id).where.not(completed_at: nil)
                                  .pluck(:module_key, :step_key).to_set { |m, s| "#{m}/#{s}" }
  end

  def save_seen(map)
    return if map.empty?

    @user.update!(ui_settings: @user.ui_settings.to_h.merge(SETTING => seen_map.merge(map)))
    @items = nil
  end
end
