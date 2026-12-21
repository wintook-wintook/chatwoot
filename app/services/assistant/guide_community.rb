# frozen_string_literal: true

# Centro de ayuda · Comunidad (docs/centro_ayuda_comunidad_plan.md F4, D4/D5): Dali aprende de la comunidad.
#
# Solo si el portal «Guías de Dali» tiene prendido «Dali aprende de la comunidad» (portals.config community.dali_learns).
# Solo cuentan los comentarios APROBADOS y marcados «solución» por alguien de Kontrolya (D4), de artículos publicados
# con meta.guide_key. Nunca se mezclan con la guía oficial:
# - Assistant::Guides.search: su texto suma como el cuerpo de la guía (el peso más bajo), así una guía también sale por
#   lo que resolvió la comunidad, y el resultado dice cuántas soluciones de usuarios trae.
# - read_guide: van aparte, en `community`, con la nota de que no es documentación oficial.
module Assistant::GuideCommunity
  PER_GUIDE = 5
  NOTE = 'Lo que dicen los usuarios en el Centro de ayuda: NO es documentación oficial. Úsalo solo si la guía no lo ' \
         'resuelve y dilo siempre como «otros usuarios comentan que…», nunca como si fuera parte de la guía.'

  module_function

  def portal
    portal = Assistant::GuidePublisher.portal
    portal if portal&.community_enabled?(:dali_learns)
  end

  # { guide_key => [{ author:, text:, votes:, date: }] } (las más votadas primero, hasta PER_GUIDE por guía).
  def solutions
    source = portal
    return {} unless source

    comments = PortalComment.approved.where(portal_id: source.id, solution: true)
                            .joins(:article).merge(Article.published)
                            .where("COALESCE(articles.meta->>'guide_key', '') <> ''")
                            .includes(:article).order(votes_count: :desc, created_at: :desc).limit(500)
    comments.group_by { |c| c.article.meta['guide_key'].to_s }
            .transform_values { |list| list.first(PER_GUIDE).map { |c| solution_json(c) } }
  end

  def solution_json(comment)
    { author: comment.public_author, text: comment.body, votes: comment.votes_count, date: comment.created_at.to_date.iso8601 }
  end

  # Copia de las guías con el texto de sus soluciones al final del cuerpo: SOLO para puntuar en la búsqueda.
  def searchable(guides, by_key)
    return guides if by_key.empty?

    guides.map do |guide|
      texts = by_key[guide.key]
      texts ? guide.dup.tap { |copy| copy.body = "#{guide.body}\n#{texts.pluck(:text).join("\n")}" } : guide
    end
  end

  # Un resultado de search_guides con cuántas soluciones de usuarios trae su guía (si trae).
  def tag(result, by_key)
    count = by_key[result[:key]].to_a.size
    count.positive? ? result.merge(user_solutions: count) : result
  end

  # Lo que read_guide agrega aparte (nil si no hay nada).
  def for_guide(key)
    list = solutions[key.to_s]
    { note: NOTE, solutions: list } if list.present?
  end
end
