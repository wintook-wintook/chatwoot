# frozen_string_literal: true

# Módulos de Kontrolya (2026-12-03): paquetes comerciales de capacidades (config/kontrolya/modules.yml). Dos cosas:
#   licencia  — el derecho a usarlo: prueba (el cliente la activa una vez, vence sola) o licencia que da Kontrolya
#               (con código de activación o desde el súper administrador; sin vencimiento o hasta una fecha)
#   prendido  — con licencia, el Administrador de la cuenta lo prende o lo apaga cuando quiera (apagar solo oculta)
# Se guarda en accounts.custom_attributes['kontrolya']:
#   'modules'      { 'workshop' => { 'status' => 'active' | 'trial', 'until' => '2027-01-02' | nil, 'enabled' => false } }
#   'module_codes' [{ 'digest', 'module', 'until', 'used_at' }]  (el código solo se ve una vez, al generarlo)
# Las cuentas de antes (sin 'modules') tienen todos (migración 20261208140000 deja los que usaban).
#
#   Kontrolya::Modules.new(account).open?(:workshop)   con licencia vigente y prendido
class Kontrolya::Modules
  CATALOG = YAML.safe_load(Rails.root.join('config/kontrolya/modules.yml').read).freeze
  BY_CAPABILITY = CATALOG.flat_map { |key, mod| Array(mod['capabilities']).map { |cap| [cap, key] } }.to_h.freeze
  LICENSED = %w[active trial].freeze

  def self.keys = CATALOG.keys

  # Cobro de licencias (2026-12-03: apagado; todos los pueden usar y solo los prende o apaga el Administrador). Al
  # prenderlo (KONTROLYA_MODULE_LICENSING=true) vuelven la prueba, el código de activación y los vencimientos.
  def self.licensing? = ENV.fetch('KONTROLYA_MODULE_LICENSING', 'false') == 'true'
  def self.module_of(capability) = BY_CAPABILITY[capability.to_s]
  # Capacidad → nombre de su módulo (para el aviso «El módulo … no está activo» a quien no es Administrador).
  def self.names_by_capability = BY_CAPABILITY.transform_values { |key| CATALOG.dig(key, 'name') }

  def initialize(account)
    @account = account
  end

  def kontrolya = @account.custom_attributes.to_h[Kontrolya::Capabilities::KEY].to_h
  def saved = kontrolya['modules'].to_h

  # Las cuentas de antes (sin 'modules' guardado) tienen todos los módulos, como siempre.
  def legacy? = !kontrolya.key?('modules')

  # Licencia: active (de Kontrolya) · trial (prueba vigente) · expired (venció) · off (no tiene).
  def state(key)
    return 'active' if legacy? || !self.class.licensing?

    entry = saved[key.to_s].to_h
    return 'off' if entry.blank?
    return 'expired' if until_date(key) && Date.current > until_date(key)

    entry['status'] == 'active' ? 'active' : 'trial'
  end

  def licensed?(key) = LICENSED.include?(state(key))
  # Prendido salvo que el Administrador lo apague (2026-12-03: todos vienen prendidos).
  def enabled?(key) = legacy? || saved.dig(key.to_s, 'enabled') != false

  # El Administrador ya revisó sus módulos (prendió o apagó alguno): paso de Mi capacitación. Los que la cuenta
  # nueva trae apagados de fábrica (start_off!) no cuentan.
  def reviewed? = legacy? || saved.values.any? { |entry| !entry['initial'] }
  def open?(key) = licensed?(key) && enabled?(key)

  def until_date(key)
    value = saved.dig(key.to_s, 'until')
    value.present? ? Date.parse(value) : nil
  end

  # El cliente activa la prueba una vez; si ya la probó o ya lo tiene, no.
  def start_trial!(key, user)
    key = known!(key)
    raise ArgumentError, I18n.t('kontrolya.modules.trial_used') if !self.class.licensing? || saved.key?(key) || legacy?

    write(key, 'status' => 'trial', 'until' => (Date.current + CATALOG.dig(key, 'trial_days').to_i).iso8601, 'by' => user&.id)
  end

  # El Administrador de la cuenta lo prende o lo apaga (solo con licencia vigente).
  def set_enabled!(key, enabled)
    key = known!(key)
    grandfather!
    raise ArgumentError, I18n.t('kontrolya.modules.not_licensed') unless licensed?(key)

    entry = saved[key] || { 'status' => 'active', 'free' => true } # sin cobro de licencias: libre
    write(key, entry.except('initial').merge('enabled' => enabled ? true : false))
  end

  # Cuenta nueva (2026-12-04): nace con todos los módulos apagados; el Administrador los prende en Tu empresa ›
  # Módulos. Lo llama AccountBuilder (registro, «Crear cuenta», Google, instalación).
  def start_off!
    now = Time.current.iso8601
    store('modules' => CATALOG.keys.index_with { { 'status' => 'active', 'free' => true, 'enabled' => false, 'initial' => true, 'at' => now } })
  end

  # Kontrolya (súper administrador): licencia (sin fecha o hasta until), prueba (con días) o sin licencia.
  def set!(key, status, days: nil, until_date: nil)
    key = known!(key)
    grandfather!
    case status.to_s
    when 'active' then write(key, 'status' => 'active', 'until' => until_date&.iso8601)
    when 'trial' then write(key, 'status' => 'trial', 'until' => (Date.current + (days || CATALOG.dig(key, 'trial_days')).to_i).iso8601)
    else write(key, nil)
    end
  end

  # Kontrolya genera un código de un solo uso para esta cuenta; regresa el código (solo se ve aquí).
  def generate_code!(key, until_date: nil)
    key = known!(key)
    code = "KYA-#{SecureRandom.alphanumeric(4).upcase}-#{SecureRandom.alphanumeric(4).upcase}-#{SecureRandom.alphanumeric(4).upcase}"
    codes = kontrolya['module_codes'].to_a + [{ 'digest' => digest(code), 'module' => key, 'until' => until_date&.iso8601,
                                                'at' => Time.current.iso8601 }]
    store('module_codes' => codes)
    code
  end

  # El Administrador escribe el código: queda con licencia de ese módulo (prendido). Regresa la clave del módulo.
  def redeem!(code, user)
    codes = kontrolya['module_codes'].to_a
    found = codes.find { |c| c['digest'] == digest(code.to_s.strip.upcase) && c['used_at'].blank? }
    raise ArgumentError, I18n.t('kontrolya.modules.bad_code') unless found

    grandfather!
    found['used_at'] = Time.current.iso8601
    found['by'] = user&.id
    store('module_codes' => codes)
    write(found['module'], 'status' => 'active', 'until' => found['until'], 'enabled' => true, 'by' => user&.id)
    found['module']
  end

  # Las cuentas de antes: prendido todo módulo del que ya tenían alguna capacidad prendida; los demás, apagados
  # (para que no les aparezca nada nuevo). Los legacy_on (Agentes de IA, 2026-12-15) ya los usaban todos: prendidos.
  def grandfather!
    return unless legacy?

    capabilities = Kontrolya::Capabilities.new(@account, ignore_modules: true, by_sector: true)
    modules = CATALOG.to_h do |key, mod|
      used = mod['legacy_on'] == true || Array(mod['capabilities']).any? { |cap| capabilities.on?(cap) }
      [key, { 'status' => 'active', 'enabled' => used, 'at' => Time.current.iso8601, 'grandfathered' => true }]
    end
    store('modules' => modules)
  end

  def as_json(*)
    CATALOG.map do |key, mod|
      { key: key, name: mod['name'], about: mod['about'], for: mod['for'], capabilities: Array(mod['capabilities']),
        trial_days: mod['trial_days'], state: state(key), until: until_date(key)&.iso8601, enabled: enabled?(key),
        can_trial: self.class.licensing? && !legacy? && !saved.key?(key), expiring: expiring?(key) }
    end
  end

  private

  def known!(key)
    key = key.to_s
    raise ArgumentError, I18n.t('kontrolya.modules.unknown') unless CATALOG.key?(key)

    key
  end

  # Vence en 7 días o menos (para avisar en Módulos).
  def expiring?(key) = licensed?(key) && until_date(key).present? && until_date(key) <= Date.current + 7

  def digest(code) = Digest::SHA256.hexdigest("#{@account.id}:#{code}")

  def write(key, entry)
    modules = saved.dup
    entry ? modules[key] = entry.merge('at' => Time.current.iso8601) : modules.delete(key)
    store('modules' => modules)
  end

  def store(changes)
    attrs = @account.custom_attributes.to_h
    kontrolya = attrs[Kontrolya::Capabilities::KEY].to_h.merge(changes)
    @account.update!(custom_attributes: attrs.merge(Kontrolya::Capabilities::KEY => kontrolya))
  end
end
