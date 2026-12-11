# frozen_string_literal: true

require 'rails_helper'

# 2026-12-08: el chat interno no se cuenta ni se lista en Todas / Mías / No asignadas (tiene su sección «Chat interno»),
# para que cuadre con Informes › En vivo. Con la bandeja interna elegida, o en Menciones, sí sale.
RSpec.describe ConversationFinder do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let!(:customer) { create(:conversation, account: account, inbox: inbox, assignee: nil) }
  let!(:internal) { InternalChannel::Setup.new(account).call }

  before do
    Current.account = account
    Current.user = admin
    Current.account_user = account.account_users.find_by(user: admin)
  end

  def find(extra = {}) = described_class.new(admin, { assignee_type: 'all', status: 'open' }.merge(extra)).perform

  it 'cuenta solo conversaciones con clientes en las vistas generales', :aggregate_failures do
    general = internal.conversations.first
    result = find
    expect(result[:conversations].map(&:id)).to eq([customer.id])
    expect(result[:count]).to include(all_count: 1, unassigned_count: 1)
    expect(find(inbox_id: internal.id)[:conversations].map(&:id)).to include(general.id)
  end
end
