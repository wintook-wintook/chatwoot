# frozen_string_literal: true

require 'rails_helper'

# Centro de ayuda · Comunidad (docs/centro_ayuda_comunidad_plan.md F0).
RSpec.describe PortalCommunity do
  let(:account) { create(:account) }
  let(:portal) { create(:portal, account: account) }
  let(:dali) { create(:portal, account: account, slug: Assistant::GuidePublisher.portal_slug) }

  def turn_on(target, **options)
    target.update(config: target.config.merge('community' => options.transform_keys(&:to_s)))
  end

  it 'viene apagada' do
    expect(portal.community).to eq('comments' => false, 'chat' => false, 'dali_learns' => false, 'moderation' => 'before',
                                   'chat_retries' => 1)
    expect(portal.community_enabled?(:comments)).to be(false)
  end

  it 'guarda las casillas como verdadero o falso y no toca los idiomas' do
    portal.update!(config: { 'allowed_locales' => %w[es en], 'default_locale' => 'es' })
    expect(turn_on(portal, comments: 'true', moderation: 'after')).to be(true)
    expect(portal.reload.community).to eq('comments' => true, 'chat' => false, 'dali_learns' => false, 'moderation' => 'after',
                                          'chat_retries' => 1)
    expect(portal.config['allowed_locales']).to eq(%w[es en])
  end

  it 'guarda las veces que el chat vuelve a buscar con 👎, entre 0 y 3' do
    turn_on(portal, chat_retries: '2')
    expect(portal.reload.community['chat_retries']).to eq(2)
    turn_on(portal, chat_retries: 9)
    expect(portal.reload.community['chat_retries']).to eq(3)
    turn_on(portal, chat_retries: 0)
    expect(portal.reload.community['chat_retries']).to eq(0)
  end

  it 'rechaza una moderación que no existe' do
    expect(turn_on(portal, moderation: 'nunca')).to be(false)
  end

  it '«Dali aprende» solo en el portal de Guías de Dali' do
    expect(turn_on(portal, dali_learns: true)).to be(false)
    expect(turn_on(dali, dali_learns: true)).to be(true)
  end

  describe 'chat' do
    it 'en un portal de cliente necesita la integración de OpenAI' do
      expect(turn_on(portal, chat: true)).to be(false)
      expect(portal.errors[:config].join).to include('OpenAI')

      create(:integrations_hook, account: account, app_id: 'openai', settings: { 'api_key' => 'sk-prueba' })
      expect(portal.reload.community_chat_available?).to be(true)
      expect(turn_on(portal, chat: true)).to be(true)
    end

    it 'si ya estaba prendido y se quitó OpenAI, guardar otra cosa no falla' do
      portal.update_columns(config: portal.config.merge('community' => { 'chat' => true })) # rubocop:disable Rails/SkipsModelValidations
      expect(portal.reload.update(name: 'Otro nombre', config: portal.config.merge('default_locale' => 'es'))).to be(true)
    end

    it 'en el portal de Dali no la necesita' do
      expect(turn_on(dali, chat: true)).to be(true)
    end
  end
end
