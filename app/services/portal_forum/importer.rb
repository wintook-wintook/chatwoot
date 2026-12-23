# Centro de ayuda · artículos traídos del foro (docs/foro_a_centro_ayuda_plan.md F3).
#
#   PortalForum::Importer.new(portal).call   → Result (y lo guarda en portal.config['forum']['last_run'])
#
# Por cada categoría palomeada lee TODOS sus temas (primero todas, para poder ligar entre temas) y por cada tema:
#
#   ¿ya hay artículo (meta.forum.topic_id)?
#     no                                  → CREAR (estado y autor de la configuración, D5/D9)
#     sí, editado aquí (local_edit)       → OMITIR y avisar (D4), salvo que se fuerce ese tema
#     sí, misma versión, misma categoría  → sin cambios (no se vuelve a bajar nada)
#     sí, cambió                          → ACTUALIZAR (título, contenido, categoría; el estado se respeta)
#   el tema ya no está (404 / oculto)     → ARCHIVAR (D8)
#   artículo de una categoría leída completa cuyo tema ya no salió → ARCHIVAR (D8)
#
# Un artículo archivado por el importador vuelve a su estado si el tema reaparece. Las categorías del portal que
# se pidió «crear» se crean una vez (slug foro-<slug del foro>) y quedan guardadas en la configuración.
# Si el foro falla a media categoría, esa categoría no archiva nada (no se sabe qué falta).
class PortalForum::Importer
  class Error < StandardError; end

  ACTIONS = %i[created updated unchanged skipped archived failed].freeze
  SLUG_MAX = 90
  DESCRIPTION_MAX = 180
  ERRORS_KEPT = 20
  DETAILS_KEPT = 200

  Result = Struct.new(:counts, :errors, :details, :image_failures, :started_at, :finished_at) do
    def to_h
      { 'at' => finished_at&.iso8601, 'started_at' => started_at&.iso8601,
        **counts.transform_keys(&:to_s), 'image_failures' => image_failures,
        'errors' => errors.first(ERRORS_KEPT), 'details' => details.first(DETAILS_KEPT) }
    end
  end

  # Lo que se pudo hacer antes de fallar no se pierde (está en los artículos); el resumen dice por qué paró.
  def self.record_failure(portal, message)
    forum = portal.reload.config.to_h['forum'].to_h
    run = { 'at' => Time.current.iso8601, **ACTIONS.to_h { |action| [action.to_s, 0] }, 'image_failures' => 0,
            'errors' => [message], 'details' => [], 'stopped' => true }
    portal.update_columns(config: portal.config.merge('forum' => forum.merge('last_run' => run))) # rubocop:disable Rails/SkipsModelValidations
  end

  def initialize(portal, client: nil, copier: nil, force_topic_ids: [])
    @portal = portal
    @settings = portal.forum
    @client = client || PortalForum::Client.for(portal)
    @copier = copier || ->(known) { PortalForum::ImageCopier.new(@settings['url'], known: known) }
    @force = force_topic_ids.map(&:to_i)
    @result = Result.new(ACTIONS.index_with(0), [], [], 0, Time.current, nil)
  end

  def call
    raise Error, 'el foro solo se trae al portal de Guías de Dali' unless @portal.dali_portal?
    raise Error, 'falta configurar la dirección, las categorías o el autor' unless ready?

    plan = read_forum
    Article.importing_from_forum do
      plan.each { |step| step[:topics].each { |topic| import(topic, step) } }
      archive_missing(plan.select { |step| step[:complete] })
    end
    finish
  end

  private

  def ready? = @portal.forum_configured? && author.present?

  def author = @author ||= @portal.account.users.find_by(id: @settings['author_id'])

  # Lee las categorías y todos sus temas antes de escribir nada.
  def read_forum
    forum_categories = @client.categories.index_by { |category| category[:id] }
    plan = @settings['categories'].filter_map { |entry| plan_step(entry, forum_categories[entry['forum_id']]) }
    @topics_by_id = plan.flat_map { |step| step[:topics] }.index_by { |topic| topic[:id] }
    plan
  end

  def plan_step(entry, forum_category)
    return error("la categoría «#{entry['name']}» ya no está en el foro") && nil if forum_category.nil?

    topics, complete = read_topics(forum_category)
    { entry: entry, forum_category: forum_category, target: target_category(entry, forum_category),
      topics: topics, complete: complete }
  end

  def read_topics(forum_category)
    topics = []
    @client.topics(forum_category).each { |topic| topics << topic }
    [topics, true]
  rescue PortalForum::Client::Error => e
    error("«#{forum_category[:name]}»: #{e.message} (no se archivó nada de esa categoría)")
    [topics, false]
  end

  # La categoría del portal: la elegida, o la de «crear» (se busca por su slug para no duplicarla).
  def target_category(entry, forum_category)
    chosen = entry['category_id'] && @portal.categories.find_by(id: entry['category_id'])
    return chosen if chosen

    category = @portal.categories.find_or_create_by!(slug: "foro-#{forum_category[:slug]}", locale: locale) do |new_category|
      new_category.name = forum_category[:name]
      new_category.account_id = @portal.account_id
      new_category.position = @portal.categories.where(locale: locale).maximum(:position).to_i + 1
    end
    remember_category(entry['forum_id'], category.id)
    category
  end

  def remember_category(forum_id, category_id)
    @remembered ||= {}
    @remembered[forum_id] = category_id
  end

  def locale = @portal.default_locale

  def existing
    @existing ||= @portal.articles.where("meta -> 'forum' ->> 'topic_id' IS NOT NULL")
                         .index_by { |article| article.forum_source['topic_id'].to_i }
  end

  def import(summary, step)
    article = existing[summary[:id]]
    return note(:skipped, summary, 'editado aquí') if article&.forum_local_edit? && @force.exclude?(summary[:id])

    topic = @client.topic(summary[:id])
    return note(:unchanged, summary) if unchanged?(article, topic, step[:target])

    save(article || build(summary), topic, step)
  rescue PortalForum::Client::NotFound
    archive(article, summary)
  rescue PortalForum::Client::Error, ActiveRecord::RecordInvalid => e
    note(:failed, summary, e.message)
  end

  def unchanged?(article, topic, target)
    return false if article.nil? || article.archived? || @force.include?(topic[:id])

    article.forum_source['post_version'] == topic[:post][:version] && article.category_id == target.id
  end

  def build(summary)
    @portal.articles.new(account_id: @portal.account_id, author: author, locale: locale, status: @settings['status'],
                         slug: article_slug(summary))
  end

  def save(article, topic, step)
    creating = article.new_record?
    back = returning?(article) # antes de cambiar meta: ahí dice si lo archivó el importador
    copier = @copier.call(article.forum_source['images'] || {})
    markdown = markdown_for(topic, copier)
    return note(:failed, topic, 'el tema no tiene texto') if markdown.blank?

    article.assign_attributes(title: topic[:title].truncate(255), content: markdown, description: description(markdown),
                              category: step[:target], meta: article_meta(article, topic, step, copier))
    article.status = @settings['status'] if back
    article.save!
    @result.image_failures += copier.failed.size
    note(creating ? :created : :updated, topic)
  end

  def markdown_for(topic, copier)
    PortalForum::ArticleContent.new(topic[:post][:cooked], forum_url: @settings['url'], link_for: method(:link_for),
                                                           image_for: copier.method(:call)).markdown
  end

  # Lo archivó el importador porque el tema se había ido y el tema volvió: regresa al estado de la configuración.
  def returning?(article) = article.persisted? && article.archived? && article.forum_source['archived_by_import'] == true

  def article_meta(article, topic, step, copier)
    forum = { 'topic_id' => topic[:id], 'forum_category_id' => step[:forum_category][:id], 'slug' => topic[:slug],
              'url' => topic[:url], 'post_version' => topic[:post][:version], 'synced_at' => Time.current.iso8601,
              'author' => topic[:post][:username], 'tags' => topic[:tags], 'images' => copier.known,
              'local_edit' => false, 'archived_by_import' => false }
    article.meta.to_h.merge('forum' => forum)
  end

  def archive(article, summary)
    return note(:failed, summary, 'el tema ya no está en el foro') if article.nil?
    return note(:unchanged, summary) if article.archived?

    article.update!(status: :archived, meta: article.meta.to_h.deep_merge('forum' => { 'archived_by_import' => true }))
    note(:archived, summary, 'ya no está en el foro')
  end

  # Artículos de las categorías leídas completas cuyo tema ya no salió en el foro (D8).
  def archive_missing(complete_steps)
    forum_ids = complete_steps.map { |step| step[:forum_category][:id] }
    existing.each_value do |article|
      next unless forum_ids.include?(article.forum_source['forum_category_id']) && !@topics_by_id.key?(article.forum_source['topic_id'].to_i)
      next if article.archived?

      archive(article, { id: article.forum_source['topic_id'], title: article.title })
    end
  end

  # Liga a otro tema: al artículo importado (o que se va a importar en esta vuelta). Con slug (dominio anterior del
  # foro) solo si es el mismo tema.
  def link_for(topic_id, slug)
    topic = @topics_by_id[topic_id]
    return if topic.nil? || (slug && slug != topic[:slug])

    target = existing[topic_id]&.slug || article_slug(topic)
    "/hc/#{@portal.slug}/articles/#{target}"
  end

  def article_slug(topic) = "foro-#{topic[:id]}-#{topic[:slug]}".first(SLUG_MAX).delete_suffix('-')

  def description(markdown)
    plain = markdown.gsub(/!\[[^\]]*\]\([^)]*\)/, '').gsub(/\[([^\]]*)\]\([^)]*\)/, '\1').gsub(/[#>*_`|]/, '')
    plain.squish.truncate(DESCRIPTION_MAX)
  end

  def note(action, topic, message = nil)
    @result.counts[action] += 1
    @result.details << { 'action' => action.to_s, 'topic_id' => topic[:id], 'title' => topic[:title], 'message' => message }.compact
    nil
  end

  def error(message)
    @result.errors << message
    true
  end

  def finish
    @result.finished_at = Time.current
    forum = @portal.reload.config.to_h['forum'].to_h
    forum['categories'] = forum['categories'].to_a.map do |entry|
      remembered = @remembered.to_h[entry['forum_id']]
      remembered && entry['category_id'].nil? ? entry.merge('category_id' => remembered) : entry
    end
    @portal.update_columns(config: @portal.config.merge('forum' => forum.merge('last_run' => @result.to_h))) # rubocop:disable Rails/SkipsModelValidations
    @result
  end
end
