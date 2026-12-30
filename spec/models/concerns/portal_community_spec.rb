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
                                   'chat_retries' => 1, 'agent_name' => 'Dali Soporte', 'case' => PortalCommunity::CASE_DEFAULTS,
                                   'limits' => PortalCommunity::LIMIT_DEFAULTS,
                                   'deep_review' => PortalCommunity::DeepReviewSettings::DEFAULTS)
    expect(portal.community_enabled?(:comments)).to be(false)
  end

  it 'guarda las casillas como verdadero o falso y no toca los idiomas' do
    portal.update!(config: { 'allowed_locales' => %w[es en], 'default_locale' => 'es' })
    expect(turn_on(portal, comments: 'true', moderation: 'after')).to be(true)
    expect(portal.reload.community).to eq('comments' => true, 'chat' => false, 'dali_learns' => false, 'moderation' => 'after',
                                          'chat_retries' => 1, 'agent_name' => 'Dali Soporte', 'case' => PortalCommunity::CASE_DEFAULTS,
                                          'limits' => PortalCommunity::LIMIT_DEFAULTS,
                                          'deep_review' => PortalCommunity::DeepReviewSettings::DEFAULTS)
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

  it 'el nombre de quien contesta: en una línea, hasta 40 letras y, vacío, «Dali Soporte»' do
    expect(portal.chat_agent_name).to eq('Dali Soporte')
    turn_on(portal, agent_name: "  Sofía\n de  Acme ")
    expect(portal.reload.chat_agent_name).to eq('Sofía de Acme')
    turn_on(portal, agent_name: 'a' * 60)
    expect(portal.reload.chat_agent_name.length).to eq(40)
    turn_on(portal, agent_name: ' ')
    expect(portal.reload.chat_agent_name).to eq('Dali Soporte')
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

  # docs/centro_ayuda_casos_plan.md F0: caso cuando el chat no sirvió.
  describe 'caso al acabarse los intentos del chat' do
    let(:account) { create(:account).tap { |a| a.enable_features!('case_management') } }
    let(:agent) { create(:user, account: account) }
    let(:case_type) { CaseType.ensure_defaults_for(account).first }

    it 'limpia lo que llega: modo y prioridad desconocidos vuelven al de siempre, los ids a número' do
      expect(turn_on(dali, chat: true, case: { enabled: 'true', mode: 'customer', priority: 'rara',
                                               case_type_id: case_type.id.to_s, requester_id: agent.id.to_s })).to be(true)
      expect(dali.reload.chat_case).to include('enabled' => true, 'mode' => 'internal', 'priority' => 'medium',
                                               'case_type_id' => case_type.id, 'requester_id' => agent.id)
      expect(dali.chat_case_enabled?).to be(true)
    end

    it 'el equipo de las fallas nuestras es solo de Dali y tiene que ser de la cuenta' do
      settings = { enabled: true, case_type_id: case_type.id, requester_id: agent.id }
      team = create(:team, account: dali.account)
      expect(turn_on(dali, chat: true, case: settings.merge(fault_team_id: team.id))).to be(true)
      expect(dali.reload.chat_case['fault_team_id']).to eq(team.id)
      expect(turn_on(dali, chat: true, case: settings.merge(fault_team_id: create(:team).id))).to be(false)
      expect(turn_on(portal, case: { fault_team_id: team.id })).to be(true)
      expect(portal.reload.chat_case['fault_team_id']).to be_nil
    end

    it 'pide el tipo y, si es interno, el solicitante; agente y equipo tienen que ser de la cuenta' do
      expect(turn_on(dali, chat: true, case: { enabled: true })).to be(false)
      expect(dali.errors.full_messages.join).to include('elige el tipo de caso', 'elige el solicitante')

      other = create(:user, account: create(:account))
      expect(turn_on(dali, chat: true, case: { enabled: true, case_type_id: case_type.id, requester_id: agent.id,
                                               assignee_id: other.id })).to be(false)
      expect(dali.errors.full_messages.join).to include('el agente no es de la cuenta')
    end

    it 'sin Tickets no deja prenderlo, pero lo ya guardado no impide guardar lo demás' do
      settings = { enabled: true, case_type_id: case_type.id, requester_id: agent.id }
      expect(turn_on(dali, chat: true, case: settings)).to be(true)

      account.disable_features!('case_management')
      dali.reload
      expect(dali.chat_case_enabled?).to be(false)
      expect(turn_on(dali, chat: true, comments: true, case: settings)).to be(true)
      expect(turn_on(dali, chat: true, case: settings.merge(priority: 'high'))).to be(false)
    end
  end

  describe 'límites del chat' do
    it 'vienen con los de siempre' do
      expect(portal.chat_limit(:questions_per_visitor)).to eq(20)
      expect(portal.chat_limit(:questions_per_portal)).to eq(300)
      expect(portal.chat_limit(:max_question)).to eq(500)
      expect(portal.chat_limit(:cases_per_visitor)).to eq(5)
    end

    it 'guarda lo que se elija y ajusta lo que se sale del rango al más cercano' do
      expect(turn_on(portal, limits: { questions_per_visitor: '50', questions_per_portal: 0, max_question: 99_999,
                                       cases_per_visitor: '' })).to be(true)
      expect(portal.reload.community['limits']).to eq('questions_per_visitor' => 50, 'questions_per_portal' => 1,
                                                      'max_question' => 2000, 'cases_per_visitor' => 5, 'questions_per_guest' => 10)
    end
  end
end
