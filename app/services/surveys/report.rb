# frozen_string_literal: true

# Plan-Encuestas — Clientes › Encuestas › Resultados (y lo que contesta Dali): NPS, satisfacción y esfuerzo con su
# tendencia, por persona del equipo, por encuesta y por origen, los temas de los comentarios, los últimos comentarios y
# la recuperación (a quién se le abrió caso por calificación baja y si después calificó mejor).
#
#   Surveys::Report.new(account, from: 30.days.ago, to: Time.current, survey_id: nil, evaluated_user_id: nil).call
class Surveys::Report
  MONTHS = 6
  COMMENTS = 30

  # filters: survey_id, evaluated_user_id y user_ids (solo lo suyo —vendedor o técnico—: las respuestas que lo califican).
  def initialize(account, from: nil, to: nil, **filters)
    @account = account
    @to = to || Time.current
    @from = from || 30.days.ago
    @survey_id = filters[:survey_id].presence
    @evaluated_user_id = filters[:evaluated_user_id].presence
    @user_ids = filters[:user_ids]
  end

  def call
    rows = scope.between(@from..@to).to_a
    { summary: summary(rows), trend: trend, by_person: by_person(rows), by_survey: by_survey(rows),
      by_channel: rows.group_by(&:channel).transform_values(&:size), themes: themes(rows),
      comments: comments(rows), recovery: recovery(rows) }
  end

  def self.nps(rows)
    scored = rows.filter_map(&:nps)
    return nil if scored.empty?

    (((scored.count { |n| n >= 9 } - scored.count { |n| n <= 6 }) * 100.0) / scored.size).round
  end

  def self.average(values)
    values = values.compact.map(&:to_f)
    values.empty? ? nil : (values.sum / values.size).round(1)
  end

  private

  def scope
    s = SurveyResponse.where(account_id: @account.id)
    s = s.where(survey_id: @survey_id) if @survey_id
    s = s.where(evaluated_user_id: @evaluated_user_id) if @evaluated_user_id
    s = s.where(evaluated_user_id: @user_ids) if @user_ids
    s
  end

  def summary(rows)
    { responses: rows.size, nps: self.class.nps(rows), csat: self.class.average(rows.map(&:csat)),
      ces: self.class.average(rows.map(&:ces)), low: rows.count(&:low), sent: sent_count, response_rate: response_rate }
      .merge(nps_split(rows.filter_map(&:nps)))
  end

  def nps_split(nps)
    { promoters: nps.count { |n| n >= 9 }, passives: nps.count { |n| (7..8).cover?(n) }, detractors: nps.count { |n| n <= 6 } }
  end

  def sent_count = invitations.where(sent_at: @from..@to).count

  def response_rate
    sent = invitations.where(sent_at: @from..@to)
    total = sent.count
    total.zero? ? nil : ((sent.where(status: :answered).count * 100.0) / total).round
  end

  def invitations
    s = SurveyInvitation.where(account_id: @account.id)
    s = s.where(survey_id: @survey_id) if @survey_id
    s
  end

  def trend
    start = (MONTHS - 1).months.ago.beginning_of_month
    rows = scope.between(start..@to).to_a
    (0...MONTHS).map do |i|
      month = start + i.months
      list = rows.select { |r| r.answered_at.between?(month, month.end_of_month) }
      { month: month.strftime('%Y-%m'), responses: list.size, nps: self.class.nps(list), csat: self.class.average(list.map(&:csat)) }
    end
  end

  def by_person(rows)
    users = User.where(id: rows.filter_map(&:evaluated_user_id).uniq).pluck(:id, :name).to_h
    people = rows.select(&:evaluated_user_id).group_by(&:evaluated_user_id).map { |id, list| person_row(id, users[id], list) }
    people.sort_by { |p| [-person_score(p), -p[:responses]] }
  end

  def person_row(id, name, list)
    { user_id: id, name: name, responses: list.size, nps: self.class.nps(list), csat: self.class.average(list.map(&:csat)),
      low: list.count(&:low) }
  end

  def person_score(person) = person[:csat] || person[:nps] || 0

  def by_survey(rows)
    list = rows.group_by { |r| [r.survey_id, r.title] }.map do |(id, name), group|
      { survey_id: id, name: name, responses: group.size, nps: self.class.nps(group), csat: self.class.average(group.map(&:csat)) }
    end
    list.sort_by { |s| -s[:responses] }
  end

  def themes(rows)
    pairs = rows.flat_map { |r| r.themes.map { |t| [t, r.sentiment] } }
    list = pairs.group_by(&:first).map do |theme, group|
      { theme: theme, count: group.size, negative: group.count { |(_t, s)| s == 'negative' } }
    end
    list.sort_by { |t| -t[:count] }.first(15)
  end

  def comments(rows)
    contacts = Contact.where(id: rows.filter_map(&:contact_id).uniq).pluck(:id, :name).to_h
    rows.select { |r| r.comment.present? }.sort_by(&:answered_at).reverse.first(COMMENTS).map do |r|
      { id: r.id, contact_id: r.contact_id, contact: contacts[r.contact_id], comment: r.comment, band: r.band, nps: r.nps,
        csat: r.csat&.to_f, sentiment: r.sentiment, themes: r.themes, survey: r.title, at: r.answered_at }
    end
  end

  # Calificación baja: cuántas, a cuántas se les abrió caso, cuántos casos ya se cerraron y cuántos clientes después
  # calificaron mejor (se recuperaron).
  def recovery(rows)
    low = rows.select(&:low)
    cases = CaseTicket.where(id: low.filter_map(&:recovery_case_id))
    { low: low.size, with_case: low.count(&:recovery_case_id), cases_closed: cases.where(status: %w[resolved closed]).count,
      recovered: low.count { |r| recovered?(r) } }
  end

  def recovered?(response)
    return false unless response.contact_id

    later = SurveyResponse.where(account_id: @account.id, contact_id: response.contact_id).where(answered_at: response.answered_at..)
                          .where.not(id: response.id).order(:answered_at).last
    later.present? && !later.low
  end
end
