require 'rails_helper'

RSpec.describe Support::Investigator::Catalog do
  # Si esto falla es que alguien agregó a config/support/investigator.yml algo que no debe salir de la base.
  let(:forbidden) do
    Regexp.union(/token|secret|passw|api_key|credential|provider_config|signature|audited_changes/, /url|uuid|source_id/,
                 /_login\z|\Asettings\z|\Aemail\z|phone|_email\z|email_address|\Aip\z|_ip\z/)
  end

  it 'solo nombra tablas y columnas que existen' do
    described_class.all.each do |name, entry|
      expect(entry.columns - ActiveRecord::Base.connection.columns(name).map(&:name)).to eq([]), name
    end
  end

  it 'no incluye secretos ni datos personales' do
    listed = described_class.all.flat_map { |name, entry| entry.columns.map { |column| "#{name}.#{column}" } }
    expect(listed.select { |column| column.split('.').last.match?(forbidden) }).to eq([])
    expect(described_class.all['contacts'].columns & %w[name last_name identifier custom_attributes additional_attributes]).to eq([])
    expect(described_class.all.keys & %w[access_tokens integrations_hooks installation_configs user_calendar_integrations
                                         drive_connections]).to eq([])
  end

  it 'toda tabla sin número de empresa dice cómo se limita' do
    described_class.all.each do |name, entry|
      expect(entry.scope).to include(':account_id'), name
      next unless entry.scope == described_class::BY_ACCOUNT

      expect(ActiveRecord::Base.connection.column_exists?(name, :account_id)).to be(true), name
    end
  end
end
