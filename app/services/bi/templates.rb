# frozen_string_literal: true

# Tablero de control — las plantillas por área (config/kontrolya/bi_templates.yml): 4–8 indicadores con metas de
# arranque. En el Constructor la plantilla se abre como borrador (se quitan, agregan o ajustan indicadores) y al
# guardar se crea el tablero con lo que quedó (create!); lo que la cuenta no tiene se brinca. Todo nace «aprendiendo».
module Bi::Templates
  FILE = Rails.root.join('config/kontrolya/bi_templates.yml')

  module_function

  def all = @all ||= YAML.safe_load(FILE.read).freeze

  def find(key) = all[key.to_s]

  # Las que tienen al menos 2 indicadores que esta cuenta puede usar, con cuáles sí y cuáles no.
  def for(ctx)
    all.filter_map do |key, template|
      usable = usable_indicators(template, ctx)
      next if usable.size < 2

      { key: key, name: template['name'], about: template['about'], for: template['for'], area: template['area'],
        indicators: usable.map { |i| draft_item(i) },
        skipped: Array(template['indicators']).size - usable.size }
    end
  end

  def usable_indicators(template, ctx)
    Array(template['indicators']).select { |i| Bi::Catalog.find(i['metric'])&.available?(ctx) }
  end

  # Un indicador de la plantilla como lo edita el borrador del Constructor (igual que el que llega de la pantalla).
  def draft_item(item)
    { metric: item['metric'], title: item['title'], control: item['control'].presence, pinned: item['pinned'] == true,
      spec: { 'metric' => item['metric'], 'period' => item['period'], 'compare' => item['compare'] }.compact }
  end

  def apply!(ctx, key, name: nil, time_zone: nil)
    template = find(key) or raise ArgumentError, 'No existe esa plantilla.'
    create!(ctx, { name: name.presence || template['name'], area: template['area'], template_key: key, time_zone: time_zone },
            usable_indicators(template, ctx).map { |i| draft_item(i).deep_stringify_keys })
  end

  # El tablero con los indicadores que se escogieron (borrador del Constructor o plantilla). Las métricas que este
  # usuario no puede usar se brincan. attrs: name, area, template_key, time_zone, sections.
  def create!(ctx, attrs, items)
    BiDashboard.transaction do
      board = ctx.account.bi_dashboards.create!(board_attrs(ctx, attrs))
      usable = Array(items).select { |item| Bi::Catalog.find(item.dig('spec', 'metric'))&.available?(ctx) }
      usable.each_with_index { |item, index| add(board, item, index) }
      board
    end
  end

  def board_attrs(ctx, attrs)
    { user: ctx.user, name: attrs[:name].presence || 'Mi tablero', area: board_area(attrs[:area], attrs[:template_key]),
      template_key: attrs[:template_key].presence, filters: { 'tz' => attrs[:time_zone] }.compact, sections: Array(attrs[:sections]),
      position: ctx.account.bi_dashboards.maximum(:position).to_i + 1 }
  end

  def board_area(area, template_key)
    return area if BiDashboard::AREAS.include?(area)

    find(template_key)&.dig('area').presence || 'free'
  end

  def add(board, item, position)
    board.bi_indicators.create!(title: item['title'].presence || Bi::Catalog.find(item.dig('spec', 'metric'))&.name,
                                spec: item['spec'], control: item['control'].presence,
                                companion_spec: item['companion_spec'].presence, pinned: ActiveModel::Type::Boolean.new.cast(item['pinned']) || false,
                                section: item['section'].presence, size: BiIndicator::SIZES.include?(item['size']) ? item['size'] : 'medium',
                                position: position)
  end
end
