json.id portal.id
json.color portal.color
json.custom_domain portal.custom_domain
json.header_text portal.header_text
json.homepage_link portal.homepage_link
json.name portal.name
json.page_title portal.page_title
json.slug portal.slug
json.archived portal.archived
json.account_id portal.account_id

json.config do
  json.allowed_locales do
    json.array! portal.config['allowed_locales'].each do |locale|
      json.partial! 'api/v1/models/portal_config', formats: [:json], locale: locale, portal: portal
    end
  end
end

# Comunidad (docs/centro_ayuda_comunidad_plan.md): lo que el portal prendió y si puede tener chat.
json.community portal.community
json.community_chat_available portal.community_chat_available?
json.community_pending_count portal.community_enabled?(:comments) ? portal.portal_comments.pending.count : 0
json.dali_portal portal.dali_portal?
json.dali_channels DaliChannels::InboxSettings.active_rows if portal.dali_portal? # Dali Soporte por canales (C4)
json.tickets_available portal.tickets_available? # caso al acabarse los intentos del chat

json.logo portal.file_base_data if portal.logo.present?

# Portal «Guías de Dali»: opciones de los campos de la guía en el editor del artículo.
json.dali_guides Assistant::GuidePublisher.editor_options if Article.dali_portal?(portal)

json.portal_members do
  if portal.members.any?
    json.array! portal.members.each do |member|
      json.partial! 'api/v1/models/agent', formats: [:json], resource: member
    end
  end
end

json.meta do
  json.all_articles_count articles.try(:size)
  json.archived_articles_count articles.try(:archived).try(:size)
  json.published_count articles.try(:published).try(:size)
  json.draft_articles_count articles.try(:draft).try(:size)
  json.mine_articles_count articles.search_by_author(current_user.id).try(:size) if current_user.present? && articles.any?
  json.categories_count portal.categories.try(:size)
  json.default_locale portal.default_locale
end
