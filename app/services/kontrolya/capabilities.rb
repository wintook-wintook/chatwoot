# frozen_string_literal: true

# 2026-12-03: el sector ya NO decide nada (queda guardado para las recetas por giro de después). Prendida = general,
# o lo que eligió la empresa (sin elección: prendida), dentro de un módulo prendido (Kontrolya::Modules). La
# migración 20261208140000 dejó como elección de la empresa lo que su sector le prendía, para que nada cambie.
# Antes — Plan-Organizador-Sectores, Fase 0 — juntaba las capas:
#   0. las generales (general: true en capabilities.yml): para todos, en cualquier sector, no se apagan
#   1. lo que decidió la empresa (Ajustes › Tu empresa › Capacidades)
#   2. lo que recomienda su sector (config/kontrolya/sectors.yml: base, optional, available)
#   3. General (las cuentas de antes): todo lo que existe va prendido
# y respeta la bandera de Kontrolya (flag) y las dependencias. Se guarda en
# accounts.custom_attributes['kontrolya'] = { 'sector' => 'technical_service', 'capabilities' => { 'renewals' => false } }.
#
#   Kontrolya::Capabilities.new(account).on?(:renewals)   (o account.capability?(:renewals))
class Kontrolya::Capabilities
  CATALOG = YAML.safe_load(Rails.root.join('config/kontrolya/capabilities.yml').read).freeze
  SECTORS = YAML.safe_load(Rails.root.join('config/kontrolya/sectors.yml').read).freeze
  DEFAULT_SECTOR = 'general'
  # Una cuenta nueva arranca aquí: solo lo incluido para todos, hasta que elija su sector (las de antes: General).
  STARTER_SECTOR = 'starter'
  TURNED_ON = %w[base optional].freeze
  KEY = 'kontrolya'

  def self.keys = CATALOG.keys

  def self.general?(key) = CATALOG.dig(key.to_s, 'general') == true

  # Las que se prenden y apagan (las del sector). Las que son parte de otra van con ella.
  def self.switchable_keys = keys.reject { |key| general?(key) || part_of(key) }

  def self.part_of(key) = CATALOG.dig(key.to_s, 'part_of')

  # ignore_modules: sin mirar los módulos · by_sector: con la regla de antes (el sector decidía); las dos solo para
  # las migraciones que pasan las cuentas de antes a módulos y a «elección de la empresa».
  def initialize(account, ignore_modules: false, by_sector: false)
    @account = account
    @memo = {}
    @modules = ignore_modules ? nil : Kontrolya::Modules.new(account)
    @by_sector = by_sector
  end

  attr_reader :account

  def saved = account.custom_attributes.to_h[KEY].to_h

  def sector_key = SECTORS.key?(saved['sector']) ? saved['sector'] : DEFAULT_SECTOR

  def sector = SECTORS[sector_key]

  # Ya no se elige sector (2026-12-03): nunca está pendiente.
  def sector_pending? = @by_sector && sector_key == STARTER_SECTOR

  def overrides = saved['capabilities'].to_h

  # Prendida: existe, su bandera está activa, sus dependencias están prendidas y la empresa o el sector la prenden.
  def on?(key, seen = [])
    key = key.to_s
    return @memo[key] if @memo.key?(key)

    parent = self.class.part_of(key)
    @memo[key] = available?(key, seen) && (parent ? on?(parent, seen + [key]) : chosen?(key))
  end

  def enabled = self.class.keys.select { |key| on?(key) }

  # Al pasar a otro sector no se apaga nada de lo que el sector de antes prendía: queda como decisión de la
  # empresa. Desde General (todo prendido) sí se acomoda a lo del sector nuevo.
  def carried_over(new_sector_key)
    return [] if sector['all']

    new_sector = SECTORS[new_sector_key.to_s].to_h
    return [] if new_sector['all']

    self.class.switchable_keys.select do |key|
      on?(key) && source(key).in?(%w[sector base]) && TURNED_ON.exclude?(new_sector.dig('capabilities', key))
    end
  end

  # general (para todos) u optional (se prende o se apaga). Con by_sector, como la recomendaba su sector.
  def role(key)
    return 'general' if self.class.general?(key)
    return 'optional' unless @by_sector

    sector['all'] ? 'optional' : sector.dig('capabilities', key.to_s)
  end

  # De dónde sale su estado (para la pantalla): flag, general, base, company, sector.
  def source(key)
    key = key.to_s
    return 'flag' unless flag_on?(CATALOG[key])
    return role(key) if %w[general base].include?(role(key))

    return 'company' if overrides.key?(key)

    @by_sector ? 'sector' : 'default'
  end

  # Para Ajustes › Tu empresa y el súper administrador.
  def as_json(*)
    { sector: sector_key, sector_pending: sector_pending?, sectors: visible_sectors, sector_request: saved['sector_request'],
      capabilities: CATALOG.reject { |_key, cap| cap['part_of'] }.map { |key, cap| capability_row(key, cap) },
      modules: Kontrolya::Modules.new(account).as_json, module_licensing: Kontrolya::Modules.licensing? }
  end

  # Súper administrador: módulos prendidos y capacidades prendidas.
  def summary
    modules = Kontrolya::Modules.new(account)
    on = Kontrolya::Modules.keys.select { |key| modules.open?(key) }.map { |key| Kontrolya::Modules::CATALOG.dig(key, 'name') }
    "Módulos: #{on.presence&.join(', ') || 'ninguno'} · prendidas: #{enabled.map { |k| CATALOG.dig(k, 'name') }.join(', ')}"
  end

  private

  # Existe, ya está hecha, su bandera está activa y lo que necesita está prendido.
  def available?(key, seen)
    cap = CATALOG[key]
    return false unless cap && cap['status'] == 'ready' && seen.exclude?(key) && flag_on?(cap) && module_open?(key)

    Array(cap['depends']).all? { |dep| on?(dep, seen + [key]) }
  end

  def flag_on?(cap) = cap['flag'].blank? || account.feature_enabled?(cap['flag'])

  # La capacidad de un módulo (Kontrolya::Modules) solo con el módulo activo o en prueba.
  def module_open?(key)
    mod = Kontrolya::Modules.module_of(key)
    mod.nil? || @modules.nil? || @modules.open?(mod)
  end

  def chosen?(key)
    return true if %w[general base].include?(role(key))
    return overrides[key] == true if overrides.key?(key)
    return true unless @by_sector # sin elección: prendida (la apaga el módulo o la empresa)

    sector['all'] || %w[optional].include?(role(key))
  end

  def capability_row(key, cap)
    mod = Kontrolya::Modules.module_of(key)
    { key: key, code: Array(cap['code']).join(', '), name: cap['name'], about: cap['about'], depends: Array(cap['depends']),
      role: role(key), on: on?(key), source: source(key), locked: !flag_on?(cap), beta: cap['beta'] == true,
      module: mod, module_open: module_open?(key) }
  end

  def visible_sectors
    SECTORS.select { |_k, s| s['visible'] }.map do |key, s|
      { key: key, code: s['code'], name: s['name'], about: s['about'], giros: Array(s['giros']), status: s['status'],
        selectable: s['selectable'] == true, all: s['all'] == true, capabilities: s['capabilities'].to_h }
    end
  end
end
