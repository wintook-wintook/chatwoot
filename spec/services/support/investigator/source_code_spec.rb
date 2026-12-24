require 'rails_helper'

RSpec.describe Support::Investigator::SourceCode do
  let(:root) { Pathname(Dir.mktmpdir) }
  let(:source) { described_class.new(root: root) }

  before do
    { 'app/models/venta.rb' => "class Venta\n  API_KEY = 'zxcvbnm12345'\nend\n", 'app/datos.csv' => 'Venta', 'lib/.oculto.rb' => 'Venta',
      'config/secrets.yml' => 'Venta', 'config/credentials/production.yml' => 'Venta', 'app/credentials.rb' => 'Venta', '.env' => 'CLAVE=Venta',
      'log/production.log' => 'Venta', '.git/config' => 'Venta', 'config/routes.rb' => '# Venta' }.each do |name, text|
      root.join(name).dirname.mkpath
      root.join(name).write(text)
    end
    File.symlink(root.join('.env'), root.join('app/atajo.rb'))
    File.symlink('/etc', root.join('app/fuera'))
  end

  after { FileUtils.remove_entry(root) }

  it 'busca solo en lo permitido y tapa secretos' do
    found = source.search(query: 'venta')
    expect(found[:resultados].pluck(:archivo)).to contain_exactly('app/models/venta.rb', 'config/routes.rb')
    expect(source.search(query: 'api_key')[:resultados].first).to include(linea: 2, texto: "API_KEY = '[oculto]'")
    expect(source.search(query: 'venta', folder: 'app/models')[:resultados].size).to eq(1)
    expect { source.search(query: 'a') }.to raise_error(Support::Investigator::Denied)
  end

  it 'lee por partes' do
    expect(source.read(path: 'app/models/venta.rb', from: 3)).to include(lineas_en_total: 3, texto: '3: end')
  end

  it 'no abre nada fuera de la lista, ni por un acceso directo ni subiendo de carpeta' do
    ['.env', 'config/secrets.yml', 'config/credentials/production.yml', 'app/credentials.rb', 'log/production.log', '.git/config', 'lib/.oculto.rb',
     'app/atajo.rb', 'app/fuera/passwd', '/etc/passwd', '../../../etc/passwd', 'app/../.env', 'app', 'app/no_existe.rb', "app/models/venta.rb\0.env",
     ''].each do |path|
      expect { source.read(path: path) }.to raise_error(Support::Investigator::Denied), path
    end
  end

  it 'encuentra una clase real en este sistema' do
    found = described_class.new.search(query: 'class ScheduledMessagesDeliveryJob', folder: 'app/jobs')
    expect(found[:resultados].first[:archivo]).to eq('app/jobs/scheduled_messages_delivery_job.rb')
  end
end
