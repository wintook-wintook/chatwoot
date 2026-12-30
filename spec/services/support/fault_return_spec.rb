require 'rails_helper'

# docs/dali_fallas_conocidas_plan.md K4: cuándo se dice que una falla corregida volvió.
RSpec.describe Support::FaultReturn do
  let(:account) { create(:account) }
  let(:signature) { 'KeyError|app/x.rb|call' }
  let(:known) do
    instance_double(Support::KnownFault, fixed_at: 2.days.ago, fixed_version: 'v2')
  end

  def error(version, last_at, first_at: last_at, frame: 'app/x.rb:9 call', **attrs)
    SupportInternalError.create!({ account: account, source: 'agent_2', error_class: 'KeyError', message: 'x', frames: [frame], app_version: version,
                                   fingerprint: SecureRandom.hex(16), first_at: first_at, last_at: last_at }.merge(attrs))
  end

  def seen?(key: nil, signature: self.signature) = described_class.seen?(known, key: key, signature: signature, account_id: account.id)

  it 'uno de la versión anterior a la corrección no cuenta; de una posterior, sí' do
    error('v1', 1.hour.ago, first_at: 5.days.ago)
    expect(seen?).to be(false)
    error('v3', 1.hour.ago)
    expect(seen?).to be(true)
  end

  it 'con la misma versión con que se avisó, cuenta; otro error u otra empresa, no' do
    error('v2', 3.days.ago)
    error('v2', 1.hour.ago, frame: 'app/y.rb:9 call')
    error('v2', 1.hour.ago, account: create(:account))
    expect(seen?).to be(false)
    error('v2', 1.hour.ago, first_at: 5.days.ago)
    expect(seen?).to be(true)
  end

  it 'en una pantalla: la versión la dice su error interno' do
    key = 'system.server_error.contacts.show'
    expect(seen?(key: key)).to be(false)
    SupportErrorEvent.create!(account: account, user: create(:user, account: account), http_method: 'GET', resource: 'contacts', action: 'show',
                              status: 500, reason: 'server_error', last_at: 1.hour.ago)
    expect(seen?(key: key, signature: nil)).to be(true)
    error('v1', 1.hour.ago, first_at: 5.days.ago, source: 'screen', place: 'contacts#show')
    expect(seen?(key: key)).to be(false)
  end

  it 'las colas y la IA: si salieron en la revisión, está pasando' do
    expect(seen?(key: 'system.queue', signature: nil)).to be(true)
  end
end
