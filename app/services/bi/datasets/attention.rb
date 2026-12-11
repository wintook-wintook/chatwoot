# frozen_string_literal: true

# Tablero de control — atención: primera respuesta (la mediana) y conversaciones atendidas con Reports::AttentionByUser,
# y las que nadie ha contestado ahora con Reports::UnattendedList: los mismos números que Informes › Conversaciones.
class Bi::Datasets::Attention < Bi::Datasets::Base
  def measure(metric, range, filters)
    ids = seller_ids(filters, :conversations)
    case metric.key
    when 'attention.unattended' then number(unattended(ids)[:total])
    when 'attention.first_response' then number(team(range, ids)[:first_response])
    when 'attention.handled' then number(team(range, ids)[:handled])
    end
  end

  def breakdown(metric, _dim, range, filters)
    ids = seller_ids(filters, :conversations)
    people = Reports::AttentionByUser.new(@account, range: range, user_ids: ids).people
    field = { 'attention.unattended' => :unattended, 'attention.first_response' => :first_response }.fetch(metric.key, :handled)
    people.filter_map { |p| p[field] && { id: p[:user_id], label: p[:name], value: p[field].to_f.round(1) } }
          .sort_by { |row| metric.down_is_good? ? row[:value] : -row[:value] }
  end

  def rows(_metric, filters)
    ids = seller_ids(filters, :conversations)
    unattended(ids)[:groups].flat_map { |g| g[:items] }.first(LIST_LIMIT).map do |item|
      { label: item[:contact].to_s, detail: [item[:inbox], item[:assignee]].compact_blank.join(' · '),
        value: nil, path: "#{base_path}/conversations/#{item[:id]}", since: item[:waiting_from] }
    end
  end

  private

  # Con «solo lo suyo» la persona ve lo suyo (team de una sola persona).
  def team(range, ids)
    report = Reports::AttentionByUser.new(@account, range: range, user_ids: ids)
    return report.team if ids.nil?

    row = report.people.first || {}
    { first_response: row[:first_response], handled: row[:handled].to_i }
  end

  def unattended(ids)
    @unattended ||= Reports::UnattendedList.new(@account, assignee_id: ids&.first).call
  end
end
