require 'rails_helper'

# docs/foro_a_centro_ayuda_plan.md F4: importar en segundo plano y cada noche.
RSpec.describe PortalForum::ImportJob do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:dali) do
    create(:portal, account: account, slug: Assistant::GuidePublisher.portal_slug,
                    config: { allowed_locales: %w[es], default_locale: 'es' })
  end

  before do
    dali.update_forum!(url: 'https://foro.ejemplo.com', author_id: agent.id, categories: [{ forum_id: 9, name: 'Soporte' }])
    Redis::Alfred.delete(described_class.lock_key(dali.id))
  end

  after { Redis::Alfred.delete(described_class.lock_key(dali.id)) }

  it 'corre el importador con los temas a forzar y suelta el candado' do
    importer = instance_double(PortalForum::Importer, call: nil)
    allow(PortalForum::Importer).to receive(:new).and_return(importer)

    expect(described_class.start(dali, force_topic_ids: ['5'])).to be(true)
    expect(described_class.start(dali)).to be(false)
    described_class.perform_now(dali.id, [5])

    expect(PortalForum::Importer).to have_received(:new).with(have_attributes(id: dali.id), force_topic_ids: [5])
    expect(described_class.running?(dali.id)).to be(false)
  end

  it 'si el foro no responde, lo deja dicho en el resumen' do
    client = instance_double(PortalForum::Client)
    allow(client).to receive(:categories).and_raise(PortalForum::Client::Error, 'el foro no respondió')
    allow(PortalForum::Client).to receive(:for).and_return(client)

    described_class.perform_now(dali.id)

    expect(dali.reload.forum_last_run).to include('stopped' => true, 'errors' => ['el foro no respondió'], 'created' => 0)
  end
end
