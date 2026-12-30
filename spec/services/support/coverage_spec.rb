require 'rails_helper'

# T-D28 (docs/dali_terceros_y_correo_plan.md §11): si esto falla es que el sistema creció y nadie decidió si Dali lo debe conocer.
# Qué hacer: leer el principio de config/support/coverage.yml.
RSpec.describe 'Lo que Dali conoce del sistema' do # rubocop:disable RSpec/DescribeClass
  let(:coverage) { YAML.safe_load(Rails.root.join('config/support/coverage.yml').read) }
  let(:waiting) { coverage.values_at('never', 'not_yet').flat_map(&:values).flatten }
  let(:known) { Support::Investigator::Catalog.all.keys }

  it 'toda tabla está decidida, una sola vez, y sigue existiendo' do
    connection = ActiveRecord::Base.connection
    tables = connection.tables - [ActiveRecord::Base.schema_migrations_table_name, ActiveRecord::Base.internal_metadata_table_name]
    expect(tables - known - waiting).to eq([]), "Tablas nuevas sin decidir: #{(tables - known - waiting).join(', ')}"
    expect(waiting - tables).to eq([])
    expect(waiting & known).to eq([])
    expect(waiting.tally.select { |_name, times| times > 1 }).to eq({})
  end

  it 'todo canal tiene su nombre' do
    channels = Rails.root.glob('app/models/channel/*.rb').map { |path| path.basename('.rb').to_s }
    names = YAML.safe_load(Rails.root.join('config/support/channels.yml').read)['names'].keys
    expect(channels - names).to eq([])
  end

  it 'toda integración está decidida' do
    apps = YAML.safe_load(Rails.root.join('config/integration/apps.yml').read).keys
    expect(coverage['integrations'].values.flatten).to match_array(apps)
  end
end
