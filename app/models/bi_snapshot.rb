# frozen_string_literal: true

# Tablero de control (BI0) — la foto diaria de una métrica «de foto» (embudo abierto, cartera vencida, tareas
# vencidas…). Hoy solo existe la foto de hoy: con esto se puede comparar contra el pasado. La toma Bi::SnapshotJob.
#   data: { 'value' => 123.0, 'by_currency' => { 'MXN' => 123.0 } }
class BiSnapshot < ApplicationRecord
  belongs_to :account
end
