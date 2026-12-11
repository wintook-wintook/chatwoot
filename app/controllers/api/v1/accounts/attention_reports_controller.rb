# frozen_string_literal: true

# Informes › Conversaciones › Por usuario (2026-12-07): la tabla de cómo atiende cada persona y lo que contestó la IA
# (Reports::AttentionByUser). Quien ve Informes (ReportPolicy#view?).
#
#   GET attention_report?since=&until=&business_hours=  → { people: [...], ai: {...}, team: {...} }
class Api::V1::Accounts::AttentionReportsController < Api::V1::Accounts::BaseController
  MAX_DAYS = 366

  def show
    authorize :report, :view?
    render json: Reports::AttentionByUser.new(Current.account, range: range,
                                                               business_hours: ActiveModel::Type::Boolean.new.cast(params[:business_hours])).call
  end

  private

  def range
    till = params[:until].present? ? Time.zone.at(params[:until].to_i) : Time.current
    since = params[:since].present? ? Time.zone.at(params[:since].to_i) : till - 30.days
    [since, till - MAX_DAYS.days].max..till
  end
end
