# frozen_string_literal: true

# Artículos traídos del foro (docs/foro_a_centro_ayuda_plan.md F3). Llevan meta['forum']:
#   topic_id, forum_category_id, slug (el del tema en el foro), url, post_version, synced_at, author (usuario del
#   foro), images ({ url del foro => copia }), local_edit, archived_by_import
#
# D4: si alguien cambia aquí el título, el contenido o la categoría (fuera del importador), se marca local_edit y el importador
# ya no lo sobrescribe: queda «omitido» en el resumen.
module ArticleForumSource
  extend ActiveSupport::Concern

  IMPORTING = :portal_forum_importing

  included do
    before_update :mark_forum_local_edit, if: :forum_article?
  end

  class_methods do
    # Lo que se guarda dentro del bloque lo hace el importador: no cuenta como edición local.
    def importing_from_forum
      previous = Thread.current[IMPORTING]
      Thread.current[IMPORTING] = true
      yield
    ensure
      Thread.current[IMPORTING] = previous
    end

    def importing_from_forum? = Thread.current[IMPORTING] == true
  end

  def forum_article? = meta.to_h['forum'].is_a?(Hash) && meta.to_h.dig('forum', 'topic_id').present?

  def forum_source = meta.to_h['forum'].to_h

  def forum_local_edit? = forum_source['local_edit'] == true

  private

  def mark_forum_local_edit
    return if self.class.importing_from_forum? || !(title_changed? || content_changed? || category_id_changed?)

    self.meta = meta.to_h.merge('forum' => forum_source.merge('local_edit' => true))
  end
end
