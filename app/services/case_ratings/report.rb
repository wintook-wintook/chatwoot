# frozen_string_literal: true

# Plan-Organizador-Sectores F1.5 — Informes › Calificaciones: lo que calificaron los clientes en el mes (casos de
# servicio con csat_at en el mes), con promedio y cantidad por técnico (responsable), por tipo de caso y por cliente,
# cuántas se pidieron (survey_requested_at) y los comentarios.
#
#   CaseRatings::Report.new(account, month: '2026-11').call
class CaseRatings::Report
  COMMENTS = 200

  def initialize(account, month: nil)
    @account = account
    @month = parse(month)
  end

  def call
    rated = scope.where(csat_at: range).to_a
    { month: @month.strftime('%Y-%m'), summary: summary(rated), by_assignee: group(rated) { |t| person(t.assignee) },
      by_type: group(rated) { |t| t.case_type ? { id: t.case_type_id, name: t.case_type.name } : { id: nil, name: nil } },
      by_client: group(rated) { |t| client(t) }, comments: comments(rated) }
  end

  private

  def parse(month)
    Date.strptime(month.to_s, '%Y-%m')
  rescue ArgumentError
    Time.current.to_date.beginning_of_month
  end

  def range = @month.in_time_zone.all_month

  def scope
    scope = @account.case_tickets.left_joins(:case_type).where(case_types: { case_class: [nil, *service_classes] })
                    .includes(:assignee, :case_type, :contact, :organization)
    ids = @account.internal_org_ids # «Uso interno»: no se califica
    return scope if ids.empty?

    scope.where('case_tickets.organization_id IS NULL OR case_tickets.organization_id NOT IN (?)', ids)
  end

  def service_classes = CaseType.case_classes.slice('support', 'work_order').values

  def summary(rated)
    requested = scope.where(survey_requested_at: range).count
    stats(rated).merge(requested: requested)
  end

  def stats(list)
    ratings = list.map(&:csat_rating)
    { count: ratings.size, average: ratings.empty? ? nil : (ratings.sum.to_f / ratings.size).round(2),
      low: ratings.count { |r| r <= 2 } }
  end

  def group(rated, &)
    rated.group_by(&).map { |key, list| key.merge(stats(list)) }
         .sort_by { |row| [-row[:count], row[:name].to_s] }
  end

  def person(user) = user ? { id: user.id, name: user.name } : { id: nil, name: nil }

  def client(ticket)
    org = ticket.organization
    return { id: "o#{org.id}", name: org.name } if org

    ticket.contact ? { id: "c#{ticket.contact_id}", name: ticket.contact.name } : { id: nil, name: nil }
  end

  def comments(rated)
    rated.sort_by { |t| -t.csat_at.to_i }.first(COMMENTS).map do |t|
      { ticket_id: t.id, folio: t.folio, title: t.title, rating: t.csat_rating, comment: t.csat_comment, at: t.csat_at,
        client: client(t)[:name], assignee: t.assignee&.name, case_type: t.case_type&.name }
    end
  end
end
