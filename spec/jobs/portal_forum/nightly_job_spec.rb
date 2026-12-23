require 'rails_helper'

# docs/foro_a_centro_ayuda_plan.md F4 (D3): revisión nocturna del foro.
RSpec.describe PortalForum::NightlyJob do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:dali) do
    create(:portal, account: account, slug: Assistant::GuidePublisher.portal_slug,
                    config: { allowed_locales: %w[es], default_locale: 'es' })
  end

  before do
    dali.update_forum!(url: 'https://foro.ejemplo.com', author_id: agent.id, categories: [{ forum_id: 9, name: 'Soporte' }])
    Redis::Alfred.delete(PortalForum::ImportJob.lock_key(dali.id))
  end

  after { Redis::Alfred.delete(PortalForum::ImportJob.lock_key(dali.id)) }

  it 'solo encola los portales que pidieron la revisión nocturna' do
    expect { described_class.perform_now }.not_to have_enqueued_job(PortalForum::ImportJob)

    dali.update_forum!(url: 'https://foro.ejemplo.com', author_id: agent.id, nightly: true,
                       categories: [{ forum_id: 9, name: 'Soporte' }])
    expect { described_class.perform_now }.to have_enqueued_job(PortalForum::ImportJob).with(dali.id, [])
  end
end
