# frozen_string_literal: true

require 'rails_helper'

# Dali — «todas las conversaciones abiertas» y «las sin responsable» (2026-12-07), con los permisos de su rol: todas (las
# de sus bandejas), solo las suyas con «solo lo suyo» (y lo dice) o ninguna sin acceso.
RSpec.describe Assistant::TeamConversations do
  let(:account) { create(:account) }
  let(:admin_user) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent, name: 'Ana') }
  let(:inbox) { create(:inbox, account: account, name: 'WhatsApp') }
  let(:other_inbox) { create(:inbox, account: account, name: 'Correo') }

  before do
    create(:inbox_member, inbox: inbox, user: agent)
    create(:conversation, account: account, inbox: inbox, assignee: agent)
    create(:conversation, account: account, inbox: inbox, assignee: admin_user)
    create(:conversation, account: account, inbox: inbox, assignee: nil)
    create(:conversation, account: account, inbox: other_inbox, assignee: nil)
  end

  def grant_for(user, conversations: nil)
    au = account.account_users.find_by(user: user)
    if conversations
      role = AccessRole.for_account(account).find { |r| r.key == 'viewer' }
      role.update!(areas: role.areas.merge('conversations' => conversations))
      au.update!(access_role: role)
    end
    Access::Grant.for(au.reload)
  end

  def list(user, grant, whose)
    Assistant::Tools.new(account: account, user: user, grant: grant, zone: Time.zone)
                    .call('my_conversations', { 'whose' => whose, 'filter' => 'open' })[:result]
  end

  it 'el administrador ve todas, con su responsable y los totales; y las sin asignar' do
    result = list(admin_user, grant_for(admin_user), 'all')
    expect(result[:total]).to eq(4)
    expect(result[:by_assignee]).to include('Ana' => 1, 'Sin asignar' => 2)
    expect(result[:by_inbox]).to include('WhatsApp' => 3, 'Correo' => 1)
    expect(list(admin_user, grant_for(admin_user), 'unassigned')[:total]).to eq(2)
  end

  it 'con «solo lo suyo» ve solo las suyas (de sus bandejas) y se le dice' do
    result = list(agent, grant_for(agent, conversations: 'own'), 'all')
    expect(result[:conversations].pluck(:assignee).uniq - [nil]).to eq(['Ana'])
    expect(result[:note]).to include('solo ves tus conversaciones')
  end

  it 'con todo, solo las de sus bandejas; sin acceso, nada' do
    expect(list(agent, grant_for(agent, conversations: 'all'), 'all')[:total]).to eq(3)
    expect(list(agent, grant_for(agent, conversations: 'none'), 'all')[:error]).to include('No tienes acceso')
  end
end
