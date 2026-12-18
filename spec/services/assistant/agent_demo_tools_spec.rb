# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Assistant::AgentDemoTools do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:grant) { Access::Grant.for(account.account_users.find_by(user_id: user.id)) }
  let(:tools) { Assistant::Tools.new(account: account, user: user, grant: grant, zone: Time.zone) }
  let(:executor) { Assistant::Executor.new(account: account, user: user, grant: grant, zone: Time.zone) }
  let(:inbox) { create(:channel_email, account: account).inbox }
  let!(:agent) do
    Motor2::Functions::Form.new(account, { kind: 'prospects', name: 'Prospectos Facebook', enabled: true, inbox_ids: [inbox.id], settings: {} },
                                user: user).save
  end

  it 'propone la liga por nombre del agente y al confirmar la crea con esos días' do
    result = tools.call('propose_agent_demo_link', { 'agent_name' => 'prospectos', 'days' => 5, 'name' => 'Taller Pérez' })
    proposal = result[:proposal]
    expect(proposal['payload']).to include('agent_id' => agent.id, 'days' => 5)

    done = executor.call('agent_demo_link', proposal['payload'])
    link = AgentDemoLink.last
    expect(link.tracking_template).to eq(agent)
    expect(link.expires_at.to_date).to eq(5.days.from_now.to_date)
    expect(done['label']).to include(link.url)
  end

  it 'pregunta los días si no son válidos' do
    result = tools.call('propose_agent_demo_link', { 'agent_id' => agent.id, 'days' => 0 })

    expect(result[:result][:error]).to include('días')
  end

  it 'quien no es Administrador no comparte agentes' do
    seller = create(:user, account: account, role: :agent)
    seller_grant = Access::Grant.for(account.account_users.find_by(user_id: seller.id))
    seller_tools = Assistant::Tools.new(account: account, user: seller, grant: seller_grant, zone: Time.zone)

    expect(seller_tools.call('propose_agent_demo_link', { 'agent_id' => agent.id, 'days' => 3 })[:result][:error]).to include('Administrador')
  end
end
