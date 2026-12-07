# frozen_string_literal: true

require 'rails_helper'

# Dali — «dame un análisis de las conversaciones», «analiza a Juan», «¿cómo voy?», «compara a mis vendedores»
# (Informes › Conversaciones › Análisis de conversaciones).
RSpec.describe Assistant::AnalysisTools do
  let(:account) { create(:account, locale: 'es') }
  let(:admin_user) { create(:user, account: account, role: :administrator, name: 'Laura Jefa') }
  let(:agent_user) { create(:user, account: account, role: :agent, name: 'Juan Vendedor') }
  let(:analysis) { { 'topics' => [{ 'label' => 'Precios', 'count' => 3, 'examples' => [5] }], 'sample_size' => 12 } }
  let(:analyst) { instance_double(Cases::Ai::ConversationAnalyst, available?: true, analyze: analysis) }
  let(:seller) { instance_double(Cases::Ai::SellerReview, review: { 'mode' => 'user' }) }
  let(:team) { instance_double(Cases::Ai::TeamReview, review: { 'mode' => 'compare' }) }

  def tools_for(user)
    grant = account.account_users.find_by(user: user).access_grant
    Assistant::Tools.new(account: account, user: user, grant: grant, zone: Time.zone)
  end

  def run(user, args = {}) = tools_for(user).call('conversation_analysis', args)[:result]

  before do
    allow(Cases::Ai::ConversationAnalyst).to receive(:new).and_return(analyst)
    allow(Cases::Ai::SellerReview).to receive(:new).and_return(seller)
    allow(Cases::Ai::TeamReview).to receive(:new).and_return(team)
    allow(CaseAiConfig).to receive(:for_account).and_return(instance_double(CaseAiConfig, active?: true))
    allow(Kontrolya::AiTrial).to receive(:available?).and_return(true)
  end

  it 'del equipo: el período (por omisión los últimos 7 días) y dónde verlo completo' do
    result = run(admin_user)
    expect(result[:analysis]).to eq(analysis)
    expect(result[:page]).to eq('Informes › Conversaciones › Análisis de conversaciones')
    expect(analyst).to have_received(:analyze).with(range: kind_of(Range), limit: 100, focus: nil)

    run(admin_user, { 'from' => '2026-11-01', 'to' => '2026-11-30', 'sample_size' => 50, 'focus' => 'support' })
    expect(analyst).to have_received(:analyze).with(range: Time.zone.parse('2026-11-01').beginning_of_day..Time.zone.parse('2026-11-30').end_of_day,
                                                    limit: 50, focus: 'support')
  end

  it 'el supervisor evalúa a una persona por nombre y compara al equipo' do
    agent_user
    expect(run(admin_user, { 'person' => 'juan' })[:analysis]).to eq('mode' => 'user')
    expect(seller).to have_received(:review).with(user: agent_user, range: kind_of(Range), limit: 100, focus: nil)

    expect(run(admin_user, { 'compare' => true })[:analysis]).to eq('mode' => 'compare')
    expect(run(admin_user, { 'person' => 'Nadie' })).to include(available: false)
  end

  it 'el usuario normal: sin persona le toca el suyo; a otro o comparar, no' do
    allow(CaseSetting).to receive(:for_account).and_return(instance_double(CaseSetting, business_summary_visible_to?: false))
    admin_user
    expect(run(agent_user)[:analysis]).to eq('mode' => 'user')
    expect(seller).to have_received(:review).with(user: agent_user, range: kind_of(Range), limit: 100, focus: nil)

    expect(run(agent_user, { 'person' => 'Laura' })).to include(available: false, hint: /tus propias/)
    expect(run(agent_user, { 'compare' => true })).to include(available: false)
    expect(analyst).not_to have_received(:analyze)
    expect(team).not_to have_received(:review)
  end
end
