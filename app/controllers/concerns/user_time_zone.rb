# frozen_string_literal: true

# 2026-12-17 — «hoy», «esta semana» y «este mes» son los de quien mira la pantalla, no los del servidor (UTC): después de
# las 6 de la tarde en México, lo que vence hoy salía vencido y el Dashboard no daba lo mismo que la lista. La pantalla
# manda `timezone` (America/Mexico_City); sin él, o con uno que no existe, queda como antes.
#
#   include UserTimeZone
#   around_action :use_user_time_zone, only: %i[index]
module UserTimeZone
  extend ActiveSupport::Concern

  private

  def use_user_time_zone(&)
    Time.use_zone(ActiveSupport::TimeZone[params[:timezone].to_s] || Time.zone, &)
  end
end
