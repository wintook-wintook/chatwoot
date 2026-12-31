# frozen_string_literal: true

# Tablero de control (BI0) — el consumo de IA consultable (ai_usage_daily): cada respuesta buena de OpenAI de los
# servicios de Kontrolya (Cases::Ai::BaseService: Dali, el Constructor, Agentes listos, Seguimiento IA, IA de casos)
# suma un uso, sus tokens y su costo estimado, por cuenta, día, quién y modelo. Un solo UPSERT por respuesta; si algo
# falla no toca la respuesta. Los Agentes a medida (otro motor) no pasan por aquí.
module Kontrolya::AiUsage
  # Dólares por millón de tokens (entrada, salida), tarifa pública; lo que no está usa DEFAULT.
  PRICES = { 'gpt-4o-mini' => [0.15, 0.60], 'gpt-4o' => [2.50, 10.0], 'gpt-4.1' => [2.0, 8.0],
             'gpt-4.1-mini' => [0.40, 1.60], 'gpt-4.1-nano' => [0.10, 0.40],
             'gpt-6-luna' => [0.10, 0.50], 'gpt-6.1-terra' => [1.0, 5.0], 'gpt-6.2-sol' => [2.0, 10.0] }.freeze
  DEFAULT = [0.40, 1.60].freeze
  SOURCES = { 'Assistant::Chat' => 'dali', 'CrmBuilder::Chat' => 'constructor', 'Motor2::Runner' => 'agents',
              'AiFollowUps::Runner' => 'follow_up', 'Bi::BuilderChat' => 'constructor' }.freeze

  module_function

  def source_for(klass) = SOURCES.fetch(klass.to_s) { klass.to_s.start_with?('Cases::Ai') ? 'cases' : 'other' }

  def record(account, response, source)
    return unless account && response.is_a?(Net::HTTPSuccess)

    body = JSON.parse(response.body.to_s)
    usage = Kontrolya::OpenaiRequest.usage(body['usage'].to_h)
    model = body['model'].to_s.sub(/-\d{4}-\d{2}-\d{2}\z/, '')
    add(account, source, model, usage['prompt_tokens'].to_i, usage['completion_tokens'].to_i)
  rescue StandardError => e
    Rails.logger.warn("[AiUsage] #{e.class}: #{e.message}")
  end

  def add(account, source, model, prompt, completion)
    price_in, price_out = PRICES.fetch(model, DEFAULT)
    cost = ((prompt * price_in) + (completion * price_out)) / 1_000_000.0
    sql = <<~SQL.squish
      INSERT INTO ai_usage_daily (account_id, day, source, model, calls, prompt_tokens, completion_tokens, cost_usd)
      VALUES (?, ?, ?, ?, 1, ?, ?, ?)
      ON CONFLICT (account_id, day, source, model) DO UPDATE SET calls = ai_usage_daily.calls + 1,
        prompt_tokens = ai_usage_daily.prompt_tokens + EXCLUDED.prompt_tokens,
        completion_tokens = ai_usage_daily.completion_tokens + EXCLUDED.completion_tokens,
        cost_usd = ai_usage_daily.cost_usd + EXCLUDED.cost_usd
    SQL
    values = [sql, account.id, Date.current, source, model, prompt, completion, cost.round(6)]
    # El consumo se anota aunque se esté probando sin dejar escribir (Support::Investigator::Repeat): se gastó de verdad.
    ActiveRecord::Base.while_preventing_writes(false) do
      ActiveRecord::Base.connection.exec_insert(ActiveRecord::Base.sanitize_sql_array(values))
    end
  end
end
