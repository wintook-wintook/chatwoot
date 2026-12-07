# frozen_string_literal: true

require 'rails_helper'

# Avisos de lo que es de la organización sin contacto (2026-12-07): van al contacto principal de la organización (o al
# que platicó más reciente); el agente de WhatsApp sabe de los casos de su empresa sin contacto, sin tomarlos como suyos.
RSpec.describe CaseTicket do
  let(:account) { create(:account) }
  let(:organization) { Organization.create!(account: account, name: 'Hotel Sol') }
  let!(:juan) { create(:contact, account: account, name: 'Juan', organization: organization, last_activity_at: 2.days.ago) }
  let!(:pedro) { create(:contact, account: account, name: 'Pedro', organization: organization, last_activity_at: 1.hour.ago) }
  let(:type) { CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6') }
  let(:ticket) { described_class.create!(account: account, title: 'Falla del chiller', case_type: type, origin: :manual, organization: organization) }

  it 'sin contacto avisa al que platicó más reciente y, con principal, al principal' do
    expect(ticket.notify_contact).to eq(pedro)
    organization.update!(primary_contact: juan)
    expect(ticket.reload.notify_contact).to eq(juan)
  end

  it 'con contacto avisa a su contacto; un caso interno a nadie' do
    ticket.update!(contact: juan)
    expect(ticket.notify_contact).to eq(juan)
    internal = described_class.create!(account: account, title: 'Interno', case_type: type, origin: :internal,
                                       requester: create(:user, account: account))
    expect(internal.notify_contact).to be_nil
  end

  it 'el agente sabe de los casos de su empresa sin contacto' do
    ticket
    lines = Motor2::CustomerContext.lines(juan)
    expect(lines.join).to include('CASOS DE SU EMPRESA').and include('Falla del chiller')
    expect(lines.grep(/SUS CASOS ABIERTOS/)).to be_empty
  end
end
