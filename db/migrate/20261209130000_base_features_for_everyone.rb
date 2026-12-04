# frozen_string_literal: true

# 2026-12-03: todo lo que es función viene prendido para TODAS las cuentas (las que ya existen y las nuevas): casos,
# oportunidades, órdenes, proyectos, agenda, base de conocimiento, WhatsApp (plantillas, coexistencia, llamadas),
# todos los canales, vista de bandeja, responder citando, etc. Las cuentas nuevas lo toman de
# ACCOUNT_LEVEL_FEATURE_DEFAULTS (config/features.yml ya las trae prendidas).
class BaseFeaturesForEveryone < ActiveRecord::Migration[7.0]
  # 2026-12-03 (más tarde): todas las de config/features.yml, menos las que esconden cosas a los agentes, las de pago
  # de Chatwoot y la conexión con el sistema administrativo (se configura).
  EXCLUDED = %w[hide_all_chats_for_agent hide_contacts_for_agent hide_filters_for_agent hide_unassigned_for_agent
                hide_all_inbox_for_agent disable_branding audit_logs response_bot sla help_center_embedding_search
                custom_roles erp_connection].freeze
  FLAGS = (YAML.safe_load(Rails.root.join('config/features.yml').read).pluck('name') - EXCLUDED).freeze

  def up
    Account.find_each do |account|
      missing = FLAGS.reject { |flag| account.feature_enabled?(flag) }
      account.enable_features!(*missing) if missing.any?
    end
    turn_on_for_new_accounts
  end

  def down; end

  private

  def turn_on_for_new_accounts
    config = InstallationConfig.find_by(name: 'ACCOUNT_LEVEL_FEATURE_DEFAULTS')
    return unless config

    value = config.value.map(&:to_h).map(&:stringify_keys)
    value.each { |feature| feature['enabled'] = true if FLAGS.include?(feature['name']) }
    (FLAGS - value.pluck('name')).each { |flag| value << { 'name' => flag, 'enabled' => true } }
    config.update!(value: value)
  end
end
