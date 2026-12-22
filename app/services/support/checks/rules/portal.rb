# Agente de soporte · F18 (docs/agente_soporte_plan.md §10.1), reglas del Centro de ayuda: «mi artículo no aparece».
# Lo que decide la portada pública (public/api/v1/portals/show): solo artículos publicados de un portal no archivado;
# por idioma (abre en el idioma principal y cada categoría vive en uno); sin categoría van a «Sin categoría» (en todos);
# cada categoría enseña sus primeros 5 (por posición) y la búsqueda solo encuentra publicados.
#   Support::Checks::Rules::Portal.new(account:, user:, grant:, zone:).call(article: 'Cómo facturar' | '42')
class Support::Checks::Rules::Portal
  WHERE = 'Centro de ayuda › Artículos'.freeze
  ON_HOME = 5

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(article: nil)
    @article = find_article(article)
    @portal = @article.portal
    Support::Report.new(check: 'module_rules', target: "El artículo «#{@article.title.to_s.truncate(60)}»", findings: findings)
  end

  private

  def findings
    blocked = [portal_finding, status_finding].compact
    return blocked if blocked.any?

    [category_finding, locale_finding, place_finding].compact.presence ||
      [finding('rules.portal.visible', 'ok', "Se ve en el Centro de ayuda «#{@portal.name}»", detail: "Su liga: #{url}")]
  end

  def find_article(value)
    scope = Article.where(account_id: @account.id).order(updated_at: :desc)
    found = (value.to_s.match?(/\A\d+\z/) && scope.find_by(id: value)) ||
            scope.find_by('title ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(value.to_s.strip)}%")
    found || raise(ArgumentError, 'No encontré ese artículo: dime su título como está en el Centro de ayuda.')
  end

  def url = "#{(@portal.custom_domain.presence || ChatwootApp.help_center_root).to_s.chomp('/')}/hc/#{@portal.slug}/articles/#{@article.slug}"

  def portal_finding
    return unless @portal.archived?

    finding('rules.portal.portal_archived', 'fail', "El Centro de ayuda «#{@portal.name}» está archivado: no se ve nada de él",
            where: 'Centro de ayuda › Ajustes', action: 'Desarchívalo si debe estar a la vista.')
  end

  def status_finding
    return if @article.published?

    state = @article.draft? ? 'en borrador' : 'archivado'
    finding("rules.portal.#{@article.status}", 'fail', "Está #{state}: no sale en la portada ni en la búsqueda", where: WHERE,
                                                                                                                 action: 'Ábrelo y dale «Publicar».',
                                                                                                                 fix: publish_fix)
  end

  # B3 (F22): solo el borrador se publica con el botón (uno archivado se archivó a propósito).
  def publish_fix = (@article.draft? ? { key: 'publish_article', params: { article_id: @article.id } } : nil)

  def category_finding
    return if @article.category_id

    finding('rules.portal.no_category', 'warn', 'No tiene categoría: sale solo en el bloque «Sin categoría» de la portada',
            where: WHERE, action: 'Ponle una categoría para que salga junto a los de su tema.')
  end

  def locale_finding
    locale = @article.category&.locale
    return if locale.nil? || locale == @portal.default_locale

    finding('rules.portal.other_locale', 'warn', "Está en otro idioma (#{locale}); la portada abre en #{@portal.default_locale}",
            detail: "Solo sale en la portada en #{locale}: …/hc/#{@portal.slug}/#{locale}.", where: WHERE,
            action: "Si es para todos, muévelo a una categoría en #{@portal.default_locale}.")
  end

  def place_finding
    return unless @article.category

    place = @article.category.articles.published.order(position: :asc).pluck(:id).index(@article.id).to_i + 1
    return if place <= ON_HOME

    finding('rules.portal.not_on_home', 'unknown', "En la portada su categoría enseña #{ON_HOME} artículos y este es el #{place}º",
            detail: "Sí está: se ve al abrir la categoría «#{@article.category.name}» y en la búsqueda.",
            action: 'Si debe verse de entrada, súbelo en el orden de la categoría.')
  end

  def finding(code, status, title,
              **opts)
    Support::Finding.new(code: code, status: status, title: title, **opts.slice(:detail, :action, :where, :fix))
  end
end
