# frozen_string_literal: true

# CrmZeus S0.1 — la conexión de la integración «Sistema administrativo (ERP)», una por cuenta. Vive en
# crm_settings.erp_connection (jsonb) y NO tiene nada que ver con Fuentes de conocimiento › Conexiones ERP
# (decisión del usuario 2026-12-18): se puede dar de alta sin ninguna conexión ahí y no aparece en esa lista.
# Para leer el ERP se arma un ExternalDbConnection en memoria (no se guarda) y así se usan los mismos adaptadores, el
# mismo cifrado de contraseña y las mismas reglas de motor por ERP.
#
#   Crm::Sync::ErpConnection.for(account)            # => ExternalDbConnection sin guardar, o nil
#   Crm::Sync::ErpConnection.save!(account, attrs)    # contraseña vacía = conservar la actual
#   Crm::Sync::ErpConnection.json(account)            # para la pantalla, sin contraseña
module Crm::Sync::ErpConnection
  NAME = 'Sistema administrativo (ERP)'
  FIELDS = %w[erp_type engine host port database company_suffix username tds_version].freeze

  module_function

  def data(account) = account.crm_setting&.erp_connection.presence

  def for(account)
    values = data(account)
    values && build(account, values)
  end

  def save!(account, attrs)
    attrs = attrs.to_h.stringify_keys
    setting = CrmSetting.for_account(account)
    current = setting.erp_connection.to_h
    values = clean(attrs)
    check_type!(values)
    connection = build(account, current.slice('password').merge(values))
    connection.password = attrs['password'] if attrs['password'].present?
    check!(connection)
    setting.update!(erp_connection: stored(connection))
  end

  def disconnect!(account)
    CrmSetting.for_account(account).update!(erp_connection: nil)
  end

  def json(account)
    values = data(account)
    values&.slice(*FIELDS)&.merge('name' => NAME, 'has_password' => values['password'].present?)
  end

  def build(account, values)
    connection = ExternalDbConnection.new(
      account_id: account.id, name: NAME, read_only: true, active: true,
      **values.slice(*(FIELDS - ['tds_version'])).symbolize_keys,
      options: values['tds_version'].present? && values['engine'] == 'mssql' ? { 'tds_version' => values['tds_version'] } : {}
    )
    connection.password = values['password'] if values['password'].present? # ya viene cifrada: se queda igual
    connection
  end

  def clean(attrs)
    values = attrs.slice(*FIELDS).transform_values { |value| value.is_a?(String) ? value.strip.presence : value }
    values['port'] = values['port'].to_i if values['port'].present?
    values['tds_version'] = values['engine'] == 'mssql' ? values['tds_version'].presence || '7.0' : nil
    values['company_suffix'] = nil unless values['erp_type'] == 'sae'
    values
  end

  def check_type!(values)
    raise Crm::Sync::Error, I18n.t('integration_apps.erp.invalid_type') unless CrmSetting::SYNC_ERP_TYPES.include?(values['erp_type'])
    raise Crm::Sync::Error, I18n.t('integration_apps.erp.invalid_engine') unless ExternalDbConnection.engines.key?(values['engine'])
  end

  # Las mismas reglas que una conexión ERP (presencia, puerto, motor por ERP), sin el nombre único: no es de esa tabla.
  def check!(connection)
    connection.valid?
    messages = connection.errors.reject { |error| error.attribute == :name }.map(&:full_message)
    messages << I18n.t('integration_apps.erp.password_required') if connection.password.blank?
    raise Crm::Sync::Error, messages.to_sentence if messages.any?
  end

  def stored(connection)
    FIELDS.index_with { |field| field == 'tds_version' ? connection.options['tds_version'] : connection[field] }
          .merge('port' => connection.port, 'password' => connection[:password]).compact
  end
end
