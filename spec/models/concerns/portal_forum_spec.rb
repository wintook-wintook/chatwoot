# frozen_string_literal: true

require 'rails_helper'

# docs/foro_a_centro_ayuda_plan.md F0: configuración del foro en el portal.
RSpec.describe PortalForum do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:dali) { create(:portal, account: account, slug: Assistant::GuidePublisher.portal_slug) }
  let(:category) { create(:category, portal: dali, account: account, locale: 'en', slug: 'soporte') }
  let(:settings) do
    { url: 'https://foro.ejemplo.com/', author_id: agent.id.to_s, nightly: '1', status: 'rara',
      categories: [{ forum_id: '9', name: ' Soporte ', category_id: '' }, { forum_id: '9', name: 'repetida' },
                   { forum_id: '', name: 'sin id' }] }
  end

  it 'viene vacía' do
    expect(dali.forum).to eq(PortalForum::FORUM_DEFAULTS)
    expect(dali.forum_configured?).to be(false)
  end

  it 'limpia lo que llega: sin diagonal final, categorías sin repetir, estado desconocido = publicados' do
    dali.update_forum!(settings)
    expect(dali.reload.forum).to include('url' => 'https://foro.ejemplo.com', 'author_id' => agent.id, 'nightly' => true,
                                         'status' => 'published', 'api_username' => 'system')
    expect(dali.forum['categories']).to eq([{ 'forum_id' => 9, 'name' => 'Soporte', 'category_id' => nil }])
    expect(dali.forum_configured?).to be(true)
  end

  it 'guarda la llave cifrada, no la pierde al guardar sin ella y la quita si se pide' do
    dali.update_forum!(settings.merge(api_key: 'llave-secreta'))
    expect(dali.reload.config['forum']['api_key']).not_to include('llave-secreta')
    expect(dali.forum_api_key).to eq('llave-secreta')
    expect(dali.forum).not_to have_key('api_key')

    dali.update_forum!(settings.merge(api_key: ''))
    expect(dali.reload.forum_api_key).to eq('llave-secreta')
    dali.update_forum!(settings.merge(clear_api_key: 'true'))
    expect(dali.reload.forum_api_key?).to be(false)
  end

  it 'no toca el resumen de la última vez ni la Comunidad al guardar' do
    dali.update!(config: dali.config.merge('community' => { 'comments' => true },
                                           'forum' => { 'last_run' => { 'created' => 3 } }))
    dali.update_forum!(settings)
    expect(dali.reload.forum_last_run).to eq('created' => 3)
    expect(dali.community_enabled?(:comments)).to be(true)
  end

  it 'liga solo a categorías de este portal' do
    dali.update_forum!(settings.merge(categories: [{ forum_id: 9, name: 'Soporte', category_id: category.id }]))
    expect(dali.reload.forum['categories'].first['category_id']).to eq(category.id)

    other = create(:category, portal: create(:portal, account: account), account: account, slug: 'otra')
    expect { dali.update_forum!(settings.merge(categories: [{ forum_id: 9, name: 'x', category_id: other.id }])) }
      .to raise_error(ActiveRecord::RecordInvalid, /no es de este portal/)
  end

  it 'pide dirección https y autor de la cuenta cuando hay categorías' do
    expect { dali.update_forum!(settings.merge(url: 'http://foro.ejemplo.com')) }.to raise_error(/https/)
    expect { dali.update_forum!(settings.merge(url: '')) }.to raise_error(/falta la dirección/)
    expect { dali.update_forum!(settings.merge(author_id: '')) }.to raise_error(/quién firma/)
    expect { dali.update_forum!(settings.merge(author_id: create(:user).id)) }.to raise_error(/no es de la cuenta/)
  end

  it 'por ahora solo aplica al portal de Guías de Dali (D1)' do
    portal = create(:portal, account: account)
    expect { portal.update_forum!(settings) }.to raise_error(/Guías de Dali/)
  end
end
