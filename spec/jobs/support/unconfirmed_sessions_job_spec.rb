require 'rails_helper'

# docs/soporte_eficiente_plan.md F3
RSpec.describe Support::UnconfirmedSessionsJob do
  let(:account) { create(:account) }

  def session(status, at) = SupportSession.open!(account: account, problem: 'x').tap { |s| s.update!(status: status, updated_at: at) }

  it 'solo las abiertas sin movimiento en 3 días' do
    old = session('open', 4.days.ago)
    recent = session('open', 2.days.ago)
    done = session('resolved', 9.days.ago)
    described_class.perform_now
    expect(old.reload).to have_attributes(status: 'unconfirmed', closed_at: be_present)
    expect([recent, done].map { |item| item.reload.status }).to eq(%w[open resolved])
  end
end
