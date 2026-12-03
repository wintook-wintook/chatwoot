# frozen_string_literal: true

# 2026-12-03: Proyectos y Órdenes de trabajo son de base. Prende las banderas case_project y case_work_order en todas
# las cuentas y en las que se creen (ACCOUNT_LEVEL_FEATURE_DEFAULTS; config/features.yml ya las trae prendidas).
class BaseCaseClassesForEveryone < ActiveRecord::Migration[7.0]
  FLAGS = %w[case_project case_work_order].freeze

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
