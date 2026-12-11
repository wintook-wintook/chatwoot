# frozen_string_literal: true

# Tablero de control — revisa un indicador (Bi::Controls::Check).
class Bi::Controls::CheckJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform(indicator_id)
    indicator = BiIndicator.find_by(id: indicator_id)
    return unless indicator

    I18n.with_locale(indicator.account.locale.presence || I18n.default_locale) { Bi::Controls::Check.new(indicator).call }
  end
end
