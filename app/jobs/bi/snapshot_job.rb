# frozen_string_literal: true

# Tablero de control (BI0) — cada noche, la foto del día de las métricas de foto (Bi::Snapshots).
class Bi::SnapshotJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Bi::Snapshots.accounts.each { |account| Bi::Snapshots.take!(account) }
  end
end
