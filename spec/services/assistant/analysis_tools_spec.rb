# frozen_string_literal: true

require 'rails_helper'

# Dali — «dame un análisis de las conversaciones» (Informes › Análisis de conversaciones).
RSpec.describe Assistant::AnalysisTools do
  let(:account) { create(:account, locale: 'es') }
  let(:admin_user) { create(:user, account: account, role: :administrator) }
  let(:agent_user) { create(:user, account: account, role: :agent) }
  let(:analysis) { { 'topics' => [{ 'label' => 'Precios', 'count' => 3, 'examples' => [5] }], 'sample_size' => 12 } }
  let(:analyst) { instance_double(Cases::Ai::ConversationAnalyst, available?: true, analyze: analysis) }

  def tools_for(user)
    grant = account.account_users.find_by(user: user).access_grant
    Assistant::Tools.new(account: account, user: user, grant: grant, zone: Time.zone)
  end

  before do
    allow(Cases::Ai::ConversationAnalyst).to receive(:new).and_return(analyst)
    allow(CaseAiConfig).to receive(:for_account).and_return(instance_double(CaseAiConfig, active?: true))
  end

  it 'analiza el período (por omisión los últimos 7 días) y dice dónde verlo completo' do
    result = tools_for(admin_user).call('conversation_analysis', {})[:result]
    expect(result[:analysis]).to eq(analysis)
    expect(result[:page]).to eq('Informes › Análisis de conversaciones')
    expect(analyst).to have_received(:analyze).with(range: kind_of(Range), limit: nil)

    tools_for(admin_user).call('conversation_analysis', { 'from' => '2026-11-01', 'to' => '2026-11-30', 'sample_size' => 50 })
    expect(analyst).to have_received(:analyze).with(range: Time.zone.parse('2026-11-01').beginning_of_day..Time.zone.parse('2026-11-30').end_of_day,
                                                    limit: 50)
  end

  it 'no es para quien no ve Mi negocio (los agentes de antes quedaron como Supervisor y sí lo ven)' do
    allow(CaseSetting).to receive(:for_account).and_return(instance_double(CaseSetting, business_summary_visible_to?: false))
    result = tools_for(agent_user).call('conversation_analysis', {})[:result]
    expect(result).to include(available: false)
    expect(analyst).not_to have_received(:analyze)
  end
end
