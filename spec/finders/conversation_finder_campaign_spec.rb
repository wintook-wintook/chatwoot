# frozen_string_literal: true

require 'rails_helper'

# «En campaña» (2026-12-18): las conversaciones sin responsable que una campaña sigue atendiendo tienen su pestaña (solo
# Administrador y Supervisor) y no se mezclan con «No asignadas» ni «Todas».
describe ConversationFinder do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:supervisor) { create(:user, account: account, role: :agent) }
  let(:seller) do
    create(:user, account: account, role: :agent).tap do |user|
      seller_role = AccessRole.for_account(account).find { |role| role.key == 'seller' }
      account.account_users.find_by(user_id: user.id).update!(access_role: seller_role)
    end
  end
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: false) }
  let!(:in_campaign) { create(:conversation, account: account, inbox: inbox, additional_attributes: { 'ai_campaign' => 7 }) }
  let!(:unassigned) { create(:conversation, account: account, inbox: inbox) }

  before do
    [supervisor, seller].each { |user| create(:inbox_member, user: user, inbox: inbox) }
    Current.account = account
  end

  def run(user, params)
    Current.account_user = account.account_users.find_by(user_id: user.id)
    described_class.new(user, params).perform
  end

  it 'el Administrador la ve en «En campaña» y no en «No asignadas» ni «Todas»' do
    result = run(admin, { assignee_type: 'campaign' })
    expect(result[:conversations].map(&:id)).to eq([in_campaign.id])
    expect(result[:count]).to include(campaign_count: 1, unassigned_count: 1, all_count: 1)

    expect(run(admin, { assignee_type: 'unassigned' })[:conversations].map(&:id)).to eq([unassigned.id])
    expect(run(admin, { assignee_type: 'all' })[:conversations].map(&:id)).to eq([unassigned.id])
  end

  it 'el Supervisor también; el Vendedor no la ve en ningún lado' do
    expect(run(supervisor, { assignee_type: 'campaign' })[:count][:campaign_count]).to eq(1)

    result = run(seller, { assignee_type: 'campaign' })
    expect(result[:conversations]).to be_empty
    expect(result[:count][:campaign_count]).to eq(0)
    expect(run(seller, { assignee_type: 'all' })[:conversations].map(&:id)).not_to include(in_campaign.id)
  end

  it 'al asignarse a alguien pasa a su «Mías»' do
    in_campaign.update!(assignee: supervisor)

    expect(run(supervisor, { assignee_type: 'me' })[:conversations].map(&:id)).to include(in_campaign.id)
    expect(run(admin, { assignee_type: 'campaign' })[:count][:campaign_count]).to eq(0)
  end

  it 'al buscar sí aparece' do
    create(:message, account: account, inbox: inbox, conversation: in_campaign, content: 'Promoción zacarías de clima')

    expect(run(admin, { q: 'zacarías' })[:conversations].map(&:id)).to include(in_campaign.id)
  end
end
