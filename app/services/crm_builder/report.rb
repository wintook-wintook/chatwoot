# frozen_string_literal: true

# Plan-Constructor-CRM — Súper Administrador › Constructor: lo que piden y no tenemos (de todas las cuentas, junto por
# tema), lo que más usan que ya existía, y cuántas cuentas platican, construyen y cuánto tardan.
#
#   CrmBuilder::Report.new(since: 90.days.ago).call
#   → { requests: [...temas], features: [[clave, título, cuentas]], funnel: { chatted:, built:, median_days: } }
class CrmBuilder::Report
  def initialize(since: nil)
    @since = since
  end

  def call
    { requests: CrmBuilder::Requests.group(request_entries), features: features, funnel: funnel }
  end

  private

  # Las pláticas de verdad (con mensajes del cliente), sin las de prueba borradas.
  def blueprints
    @blueprints ||= begin
      scope = AccountBlueprint.includes(:account).where("jsonb_array_length(messages) > 0 OR status = 'built'")
      scope = scope.where(updated_at: @since..) if @since
      scope.to_a
    end
  end

  # Una solicitud por cuenta (el borrador que sigue a una construcción repite las de antes).
  def request_entries
    blueprints.flat_map { |b| Array(b.data['requests']).map { |text| entry(b, text) } }
              .uniq { |e| [e[:account_id], e[:text].downcase] }
  end

  def entry(blueprint, text)
    { text: text, account_id: blueprint.account_id, account_name: blueprint.account&.name, at: blueprint.updated_at }
  end

  def features
    titles = Assistant::Guides.all.to_h { |g| [g.key, g.title] }
    feature_accounts.map { |key, rows| [key, titles.fetch(key, key), rows.size] }.sort_by { |row| -row.last }
  end

  # { clave => [[cuenta, clave], …] } sin repetir cuenta.
  def feature_accounts = blueprints.flat_map { |b| Array(b.data['features']).map { |key| [b.account_id, key] } }.uniq.group_by(&:last)

  def funnel
    chatted = blueprints.select { |b| Array(b.messages).any? { |m| m['role'] == 'user' } }.map(&:account_id).uniq
    first_built = AccountBlueprint.built.where(account_id: chatted).group(:account_id).minimum(:built_at)
    { chatted: chatted.size, built: first_built.size, median_days: median_days(first_built) }
  end

  # Días desde que se registró la cuenta hasta su primera construcción.
  def median_days(first_built)
    created = Account.where(id: first_built.keys).pluck(:id, :created_at).to_h
    days = first_built.map { |id, at| ((at - created[id]) / 1.day).round(1) }.sort
    days.empty? ? nil : days[days.size / 2]
  end
end
