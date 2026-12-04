# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores F1.4 Pedido al proveedor: en una oportunidad, el margen contra la cotización ganada y al
# llegar, aviso al cliente y tarea de entrega al responsable.
RSpec.describe Purchases::Orders do
  let(:account) { create(:account) }
  let(:owner) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account) }
  let(:inbox) { create(:inbox, account: account) }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:type) { CaseType.create!(account: account, name: 'Venta', color: '#8b5cf6', case_class: :commercial) }
  let(:opportunity) do
    CaseTicket.create!(account: account, case_type: type, contact: contact, assignee: owner, title: 'Laptops',
                       description: 'Laptops', priority: :medium)
  end

  it 'margen contra la cotización ganada; al llegar avisa y deja la tarea de entrega' do
    quote = Quotes::Builder.new(account, owner).create!({ contact_id: contact.id, opportunity_id: opportunity.id }, create_opportunity: false)
    quote.items.create!(account_id: account.id, description: 'Laptop', quantity: 2, unit_price: 20_000, position: 0, discount_percent: 0)
    quote.recalculate!
    quote.update!(status: :won, decided_at: Time.current)
    part = opportunity.part_orders.create!(account: account, description: 'Laptop Dell', quantity: 2, unit_cost: 15_000,
                                           supplier: 'Mayorista', quote: quote)

    panel = described_class.panel(opportunity)
    expect(panel).to include(sold: 40_000.0, cost: 30_000.0, margin: 10_000.0, percent: 25.0)

    described_class.arrive!(part, actor: owner)
    part.reload
    expect(part).to have_attributes(status: 'arrived')
    expect(part.customer_notified_at).to be_present
    expect(part.delivery_task).to have_attributes(assignee_id: owner.id, case_ticket_id: opportunity.id)
    expect(conversation.messages.outgoing.last.content).to include('Laptop Dell')
  end
end
