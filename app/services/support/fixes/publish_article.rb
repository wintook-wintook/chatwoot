# B3 (docs/agente_soporte_plan.md §10.2, F22): publicar un artículo que quedó en borrador (F18). Lo mismo que
# «Publicar»; con el permiso de la pantalla de artículos (Administrador o miembro de ese Centro de ayuda). Se puede
# deshacer (vuelve a borrador).
class Support::Fixes::PublishArticle < Support::Fixes::Base
  def allowed? = article.present? && (grant.admin? || article.portal.members.exists?(id: user.id))
  def needed? = article.draft?
  def reversible? = true
  def done = "Listo: «#{article.title}» ya se ve en «#{article.portal.name}»."

  def preview
    { what: "Publicar «#{article.title.to_s.truncate(70)}» en «#{article.portal.name}»",
      change: 'Borrador → Publicado: lo ve cualquiera que entre al Centro de ayuda', reversible: true }
  end

  def apply!
    article.update!(status: :published)
    { before: { 'status' => 'draft' }, after: { 'status' => 'published' } }
  end

  def undo!(before:, **) = article.update!(status: before['status'])

  private

  def article = @article ||= account.articles.find_by(id: params['article_id'])
end
