require 'rails_helper'

RSpec.describe Support::Investigator::FailedJobs do
  let(:account) { create(:account) }
  let(:other) { create(:account) }

  def job(args, klass: 'EnvioJob')
    item = { 'args' => args, 'error_class' => 'Timeout', 'error_message' => 'no contestó', 'retry_count' => 2, 'failed_at' => 1_798_000_000.0 }
    instance_double(Sidekiq::SortedEntry, item: item, display_class: klass, queue: 'default')
  end

  # Como los de Sidekiq: se recorren solo con bloque.
  def job_set(jobs)
    Class.new do
      include Enumerable
      define_method(:each) { |&block| jobs.each(&block) && nil }
    end.new
  end

  def gid(record) = { '_aj_globalid' => record.to_global_id.to_s }

  it 'solo trae los de la empresa y nunca lo que llevaban' do
    mine = create(:conversation, account: account)
    foreign = create(:conversation, account: other)
    retries = [job([{ 'arguments' => [gid(mine), 'texto privado'] }]), job([{ 'arguments' => [gid(foreign)] }]),
               job([{ 'account_id' => account.id }]), job([42]), job([gid(mine), gid(foreign)]),
               job([{ '_aj_globalid' => 'gid://chatwoot/Conversation/0' }])]
    allow(Sidekiq::RetrySet).to receive(:new).and_return(job_set(retries))
    allow(Sidekiq::DeadSet).to receive(:new).and_return(job_set([job([gid(account)], klass: 'OtroJob')]))

    result = described_class.new(account).call
    expect(result).to include(encontrados: 3, sin_empresa_conocida: 2)
    expect(result[:trabajos].first).to include(trabajo: 'EnvioJob', error: 'Timeout', intentos: 3, estado: 'por reintentar')
    expect(result.to_json).not_to include('texto privado')
    expect(described_class.new(account).call(name: 'otro')[:trabajos].pluck(:trabajo)).to eq(['OtroJob'])
  end
end
