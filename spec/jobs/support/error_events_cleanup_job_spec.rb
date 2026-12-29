require 'rails_helper'

# docs/agente_soporte_plan.md F1 (D9): los errores de pantalla duran 14 días.
RSpec.describe Support::ErrorEventsCleanupJob do
  it 'borra lo de más de 14 días y deja lo reciente' do
    account = create(:account)
    user = create(:user, account: account)
    base = { account: account, user: user, http_method: 'POST', resource: 'contacts', action: 'create', status: 422, reason: 'x' }
    old = SupportErrorEvent.create!(base.merge(last_at: 15.days.ago))
    fresh = SupportErrorEvent.create!(base.merge(last_at: 13.days.ago))

    described_class.perform_now

    expect(SupportErrorEvent.exists?(old.id)).to be(false)
    expect(SupportErrorEvent.exists?(fresh.id)).to be(true)
  end

  it 'los errores internos, con el mismo plazo' do
    base = { source: 'job', error_class: 'RuntimeError' }
    SupportInternalError.store!(base.merge(fingerprint: 'viejo', first_at: 15.days.ago))
    SupportInternalError.store!(base.merge(fingerprint: 'nuevo', first_at: 13.days.ago))

    described_class.perform_now
    expect(SupportInternalError.pluck(:fingerprint)).to eq(['nuevo'])
  end
end
