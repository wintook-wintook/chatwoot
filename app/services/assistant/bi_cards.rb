# frozen_string_literal: true

# Asistente (Dali) — la tarjeta de datos del Tablero de control (mismo formato que Assistant::SalesCards).
module Assistant::BiCards
  DOTS = { 'red' => '🔴', 'yellow' => '🟡', 'green' => '🟢', 'learning' => '⏳', 'gray' => '⚪' }.freeze

  module_function

  def for(name, data, account:)
    base = "/app/accounts/#{account.id}"
    case name
    when 'bi_ask' then ask(data, base)
    when 'bi_show_dashboard' then dashboard(data, base)
    end&.compact
  rescue StandardError => e
    Rails.logger.error("[Assistant] tarjeta #{name}: #{e.message}")
    nil
  end

  def ask(data, base)
    data = data.to_h.deep_stringify_keys
    metric = Bi::Catalog.find(data.dig('metric', 'key'))
    return nil unless metric

    tiles = [tile(metric.name, data['value'], metric, data['currency'])]
    tiles << { label: 'Contra el anterior', kind: 'percent', value: data.dig('compare', 'change_pct') } if data.dig('compare', 'change_pct')
    tiles << tile('Meta', data['goal'], metric, data['currency']) if data['goal']
    { title: "#{metric.name} · #{data.dig('period', 'from')} a #{data.dig('period', 'to')}", tiles: tiles,
      table: table(data, metric, base), link: { label: 'Tableros de control', path: "#{base}/control-boards" } }
  end

  def dashboard(data, base)
    rows = Array(data[:indicators]).map do |i|
      [{ value: "#{DOTS.fetch(i[:color], '⚪')} #{i[:title]}", path: "#{base}/control-boards?board=#{data.dig(:dashboard, :id)}&indicator=#{i[:id]}" },
       { value: i[:text] || '—' }, { value: i[:reason].to_s.truncate(60) }]
    end
    { title: "#{DOTS.fetch(data[:color], '⚪')} #{data.dig(:dashboard, :name)}",
      table: { columns: [{ label: 'Indicador', kind: 'text' }, { label: 'Valor', kind: 'text' }, { label: 'Por qué', kind: 'text' }], rows: rows },
      link: { label: 'Abrir el tablero', path: "#{base}/control-boards?board=#{data.dig(:dashboard, :id)}" } }
  end

  def tile(label, value, metric, currency)
    return { label: label, kind: 'money', value: value, currency: currency } if metric.money?
    return { label: label, kind: 'percent', value: value } if metric.unit == 'percent'

    { label: label, kind: 'text', value: Bi::Format.value(value, metric, currency) }
  end

  # El desglose o la lista del «quién» (sus rutas ya vienen completas: /app/accounts/…).
  def table(data, metric, _base)
    list = Array(data['breakdown']).presence || Array(data['rows'])
    return nil if list.empty?

    rows = list.first(10).map { |r| [{ value: r['label'], path: r['path'] }, cell(r, metric, data['currency'])] }
    { columns: [{ label: '', kind: 'text' }, { label: metric.name, kind: metric.money? ? 'money' : 'text' }], rows: rows }
  end

  def cell(row, metric, currency)
    return { value: row['value'] } unless metric.money? || row['currency']

    { value: row['value'], currency: row['currency'] || currency, kind: 'money' }
  end
end
