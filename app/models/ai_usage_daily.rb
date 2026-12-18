# frozen_string_literal: true

# Tablero de control (BI0) — el consumo de IA consultable: por cuenta, día, quién la usó (Dali, el Constructor, cada
# agente) y modelo. Lo suma Kontrolya::AiHealth con cada respuesta buena de OpenAI de los servicios de Kontrolya
# (Cases::Ai::BaseService y sus hijos). El costo es estimado con la tarifa pública de cada modelo (AiUsage::PRICES).
class AiUsageDaily < ApplicationRecord
  self.table_name = 'ai_usage_daily'

  belongs_to :account
end
