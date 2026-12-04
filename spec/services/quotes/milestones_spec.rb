# frozen_string_literal: true

require 'rails_helper'

# Plan-Organizador-Sectores F1.6 Cobro por hitos: plantilla, al aceptar vence el anticipo (aviso + Cobranza),
# los de fecha vencen con el proceso diario, pagado a mano o desde Cobranza, y la importación no los toca.
RSpec.describe Quotes::Milestones do
  let(:account) { create(:account) }
  let(:owner) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, name: 'Mario Duarte') }
  let(:inbox) { create(:inbox, account: account) }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:quote) do
    q = Quotes::Builder.new(account, owner).create!({ contact_id: contact.id, assignee_id: owner.id }, create_opportunity: false)
    q.items.create!(account_id: account.id, description: 'Implementación', quantity: 1, unit_price: 10_000, position: 0,
                    discount_percent: 0, tax_percent: 0)
    q.recalculate!
    q
  end

  it 'arma 30/40/30, al aceptar vence el anticipo: avisa y entra a Cobranza con fuente propia' do
    described_class.save!(quote, described_class.template('three'))
    expect(quote.milestones.map(&:amount)).to eq([3000, 4000, 3000])

    Quotes::StatusService.new(quote.reload, actor: owner).apply!('won')
    first = quote.milestones.reload.first
    expect(first).to have_attributes(status: 'due')
    expect(first.notified_at).to be_present
    expect(first.receivable).to have_attributes(source: 'kontrolya', balance: 3000, status: 'open')
    expect(conversation.messages.outgoing.last.content).to include('Anticipo', quote.folio, '/cotizacion/')
    expect(quote.milestones.second.status).to eq('pending')

    described_class.pay!(first)
    expect(first.receivable.reload).to have_attributes(status: 'paid', balance: 0)
  end

  it 'el de fecha vence con el proceso diario y lo pagado en Cobranza se refleja' do
    described_class.save!(quote, [{ 'label' => 'Único', 'amount' => 5000, 'due_kind' => 'on_date', 'due_on' => Date.current.to_s }])
    quote.update!(status: :won)
    described_class.daily(account)
    milestone = quote.milestones.reload.sole
    expect(milestone.status).to eq('due')

    milestone.receivable.update!(status: 'paid', balance: 0, paid_at: Time.current)
    described_class.daily(account)
    expect(milestone.reload.status).to eq('paid')
  end

  it 'sin la capacidad no vence nada; guardar no borra lo que ya venció' do
    catalog = Kontrolya::Capabilities::CATALOG
    capability_off(:milestones)
    described_class.save!(quote, described_class.template('half'))
    Quotes::StatusService.new(quote.reload, actor: owner).apply!('won')
    expect(quote.milestones.reload.map(&:status)).to eq(%w[pending pending])

    stub_const('Kontrolya::Capabilities::CATALOG', catalog)
    first = described_class.due!(quote.milestones.first)
    described_class.save!(quote.reload, [{ 'label' => 'Resto', 'percent' => 50 }])
    expect(quote.milestones.reload.map(&:label)).to eq(%w[Anticipo Resto])
    expect(quote.milestones.first.id).to eq(first.id)
  end

  it 'la importación de cartera (otra fuente) no cierra lo de los hitos' do
    described_class.save!(quote, described_class.template('half'))
    milestone = described_class.due!(quote.milestones.first)
    upload = account.receivables.where(source: 'upload', status: 'open')
    expect(upload).not_to include(milestone.receivable)
    expect(milestone.receivable.receivable_customer).to have_attributes(contact_id: contact.id, link_status: 'linked')
  end
end
