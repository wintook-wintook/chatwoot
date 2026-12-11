# frozen_string_literal: true

require 'rails_helper'

# Tope por persona de la asignación automática: funciona con o sin la parte Enterprise.
RSpec.describe Inbox, '#member_ids_with_assignment_capacity' do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: true) }
  let(:busy) { create(:user, account: account, role: :agent) }
  let(:free) { create(:user, account: account, role: :agent) }

  # La versión del código base (sin Enterprise::Inbox encima).
  def core_ids
    method = described_class.instance_method(:member_ids_with_assignment_capacity)
    method = method.super_method while method.owner != described_class
    method.bind_call(inbox)
  end

  before do
    [busy, free].each { |user| create(:inbox_member, inbox: inbox, user: user) }
    create_list(:conversation, 2, account: account, inbox: inbox, assignee: busy, status: :open)
    create(:conversation, account: account, inbox: inbox, assignee: busy, status: :resolved)
    create(:conversation, account: account, inbox: inbox, assignee: free, status: :open)
  end

  it 'sin tope: todos los miembros' do
    expect(core_ids).to contain_exactly(busy.id, free.id)
  end

  it 'con tope: deja fuera a quien ya tiene ese número de abiertas (las resueltas no cuentan)' do
    inbox.update!(auto_assignment_config: { max_assignment_limit: 2 })

    expect(core_ids).to contain_exactly(free.id)
    expect(inbox.member_ids_with_assignment_capacity).to contain_exactly(free.id)
  end

  it 'no acepta un tope de 0' do
    inbox.auto_assignment_config = { max_assignment_limit: 0 }
    expect(inbox).not_to be_valid
  end
end
