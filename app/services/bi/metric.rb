# frozen_string_literal: true

# Tablero de control — una métrica del catálogo (config/kontrolya/bi_metrics.yml). Ver Bi::Catalog.
class Bi::Metric
  UNITS = %w[money count percent seconds days].freeze

  attr_reader :key, :attrs

  def initialize(key, attrs)
    @key = key
    @attrs = attrs.to_h
  end

  %w[name about formula unit better kind dataset area group source goal capability].each do |field|
    define_method(field) { @attrs[field] }
  end

  def synonyms = Array(@attrs['synonyms'])

  def dims = Array(@attrs['dims'])

  def amounts? = @attrs['amounts'] == true

  def admin_only? = @attrs['admin_only'] == true

  def list? = kind == 'list'

  # Las listas también son una foto de ahora.
  def stock? = kind != 'flow'

  def flow? = kind == 'flow'

  def money? = unit == 'money'

  def down_is_good? = better == 'down'

  def area_group = group

  # ¿Existe para esta cuenta y este usuario? Su capacidad prendida, el área de su rol, «ver montos» si es dinero y
  # el Administrador si así es su pantalla.
  def available?(ctx)
    return false if capability.present? && !ctx.account.capability?(capability)
    return false if admin_only? && !ctx.admin?
    return false if amounts? && !ctx.see_amounts?

    ctx.grant.allowed?(area)
  end

  def dataset_class = "Bi::Datasets::#{dataset}".constantize

  # Lo que ve Dali y la pantalla del catálogo.
  def to_h
    { key: key, name: name, about: about, formula: formula, unit: unit, better: better, kind: kind, group: group,
      dims: dims, goal: goal, source: source }
  end
end
