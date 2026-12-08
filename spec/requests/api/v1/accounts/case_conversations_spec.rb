# frozen_string_literal: true

require 'rails_helper'

# @tickets_cases — ligar (o crear) la conversación de un caso que nació sin ella.
RSpec.describe 'Case Conversations API' do
  let(:account) { create(:account) }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account) }
  let(:soporte) { CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6') }
  let(:venta)   { CaseType.create!(account: account, name: 'Venta', color: '#8b5cf6', case_class: :commercial) }
  let(:ticket)  { CaseTicket.create!(account: account, title: 'Falla', contact: contact, case_type: soporte) }

  def link(params, target = ticket)
    post "/api/v1/accounts/#{account.id}/case_tickets/#{target.id}/conversation",
         params: params, headers: admin.create_new_auth_token, as: :json
  end

  it 'liga una conversación del contacto por su display_id y lo anota en la línea de tiempo' do
    conversation = create(:conversation, account: account, contact: contact)
    link(conversation_id: conversation.display_id)

    expect(response).to have_http_status(:created)
    expect(ticket.reload.conversation).to eq(conversation)
    event = ticket.case_events.conversation_link.last
    expect(event.payload).to include('display_id' => conversation.display_id, 'created' => false)
  end

  it 'no liga una conversación de otro contacto' do
    other = create(:conversation, account: account, contact: create(:contact, account: account))
    link(conversation_id: other.display_id)

    expect(response).to have_http_status(:unprocessable_entity)
    expect(ticket.reload.conversation).to be_nil
  end

  # Plan Actividad del caso — la principal no cambia; las siguientes quedan como adicionales.
  it 'con principal, liga la siguiente como adicional sin cambiar la principal' do
    first = create(:conversation, account: account, contact: contact)
    ticket.update!(conversation: first)
    second = create(:conversation, account: account, contact: contact)
    link(conversation_id: second.display_id)

    expect(response).to have_http_status(:created)
    expect(response.parsed_body['primary']).to be(false)
    expect(ticket.reload.conversation).to eq(first)
    expect(ticket.extra_conversations).to eq([second])
    expect(ticket.case_events.conversation_link.last.payload).to include('extra' => true)
  end

  it 'no liga dos veces la misma conversación' do
    first = create(:conversation, account: account, contact: contact)
    ticket.update!(conversation: first)
    link(conversation_id: first.display_id)

    expect(response).to have_http_status(:unprocessable_entity)
    expect(ticket.extra_conversation_links.count).to eq(0)
  end

  describe 'lista y quita' do
    let(:primary) { create(:conversation, account: account, contact: contact) }
    let(:extra)   { create(:conversation, account: account, contact: contact) }
    let!(:loose)  { create(:conversation, account: account, contact: contact) }
    let(:base)    { "/api/v1/accounts/#{account.id}/case_tickets/#{ticket.id}/conversations" }

    before do
      ticket.update!(conversation: primary)
      ticket.extra_conversation_links.create!(account: account, conversation: extra)
    end

    it 'lista las ligadas (la principal primero) y las del contacto sin ligar' do
      get base, headers: admin.create_new_auth_token, as: :json

      body = response.parsed_body
      expect(body['conversations'].pluck('display_id')).to eq([primary.display_id, extra.display_id])
      expect(body['conversations'].pluck('primary')).to eq([true, false])
      expect(body['unlinked'].pluck('display_id')).to eq([loose.display_id])
    end

    it 'quita una adicional y lo anota' do
      delete "#{base}/#{extra.display_id}", headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(ticket.extra_conversations.reload).to be_empty
      expect(ticket.case_events.conversation_unlinked.last.payload).to include('display_id' => extra.display_id)
    end

    it 'quita la principal: sube la adicional más antigua' do
      delete "#{base}/#{primary.display_id}", headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['promoted_display_id']).to eq(extra.display_id)
      expect(ticket.reload.conversation).to eq(extra)
      expect(ticket.extra_conversations).to be_empty
    end

    it 'quita la principal sin adicionales: el caso se queda sin principal' do
      ticket.extra_conversation_links.destroy_all
      delete "#{base}/#{primary.display_id}", headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['promoted_display_id']).to be_nil
      expect(ticket.reload.conversation).to be_nil
    end

    it 'desde la conversación: sus casos (principal o adicional)' do
      get "/api/v1/accounts/#{account.id}/conversations/#{extra.display_id}/case_links", headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['cases']).to contain_exactly(include('id' => ticket.id, 'primary' => false, 'editable' => true))
      get "/api/v1/accounts/#{account.id}/conversations/#{loose.display_id}/case_links", headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body['cases']).to eq([])
    end

    it 'si cambia el contacto del caso, suelta las adicionales' do
      ticket.update!(contact: create(:contact, account: account))

      expect(ticket.extra_conversation_links.reload).to be_empty
    end
  end

  # «Mover a otro caso…» y «Hacer principal».
  describe 'mover y hacer principal' do
    let(:primary) { create(:conversation, account: account, contact: contact) }
    let(:extra)   { create(:conversation, account: account, contact: contact) }
    let(:newer)   { create(:conversation, account: account, contact: contact) }
    let(:target)  { CaseTicket.create!(account: account, title: 'Otra falla', contact: contact, case_type: soporte) }
    let(:base)    { "/api/v1/accounts/#{account.id}/case_tickets/#{ticket.id}/conversations" }

    before do
      ticket.update!(conversation: primary)
      ticket.extra_conversation_links.create!(account: account, conversation: extra)
      ticket.extra_conversation_links.create!(account: account, conversation: newer, created_at: 1.minute.from_now)
    end

    def move(conversation, target_id)
      post "#{base}/#{conversation.display_id}/move", params: { target_case_id: target_id },
                                                      headers: admin.create_new_auth_token, as: :json
    end

    it 'lista los casos del mismo contacto que no están cerrados' do
      target
      CaseTicket.create!(account: account, title: 'Cerrado', contact: contact, case_type: soporte, status: :closed)
      CaseTicket.create!(account: account, title: 'Ajeno', contact: create(:contact, account: account), case_type: soporte)

      get "#{base}/move_targets", headers: admin.create_new_auth_token, as: :json

      expect(response.parsed_body['cases'].pluck('id')).to eq([target.id])
    end

    it 'mueve una adicional: en el destino sin principal queda como principal' do
      move(extra, target.id)

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['primary']).to be(true)
      expect(target.reload.conversation).to eq(extra)
      expect(ticket.reload.extra_conversations).to eq([newer])
      expect(ticket.conversation).to eq(primary)
      expect(ticket.case_events.conversation_unlinked.last.payload).to include('moved_to' => target.folio)
      expect(target.case_events.conversation_link.last.payload).to include('moved_from' => ticket.folio, 'extra' => false)
    end

    it 'mueve la principal: sube la adicional más antigua y en el destino con principal queda adicional' do
      other = create(:conversation, account: account, contact: contact)
      target.update!(conversation: other)

      move(primary, target.id)

      expect(response).to have_http_status(:ok)
      expect(ticket.reload.conversation).to eq(extra)
      expect(ticket.extra_conversations).to eq([newer])
      expect(target.reload.conversation).to eq(other)
      expect(target.extra_conversations).to eq([primary])
    end

    it 'mover la principal sin adicionales deja el caso sin principal' do
      ticket.extra_conversation_links.destroy_all
      move(primary, target.id)

      expect(ticket.reload.conversation).to be_nil
      expect(target.reload.conversation).to eq(primary)
    end

    it 'respeta la regla: no queda como principal de otro caso abierto de la misma clase' do
      CaseTicket.create!(account: account, title: 'Tercero', contact: contact, case_type: soporte, conversation: extra)

      move(extra, target.id)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to include('ya tiene el caso')
      expect(ticket.reload.extra_conversations).to include(extra)
    end

    it 'no mueve a un caso de otro contacto, cerrado o que ya la tiene' do
      foreign = CaseTicket.create!(account: account, title: 'Ajeno', contact: create(:contact, account: account), case_type: soporte)
      move(extra, foreign.id)
      expect(response).to have_http_status(:unprocessable_entity)

      target.update!(status: :closed)
      move(extra, target.id)
      expect(response).to have_http_status(:unprocessable_entity)
      expect(ticket.reload.extra_conversations).to include(extra)
    end

    it 'hace principal una adicional; la anterior queda como adicional' do
      post "#{base}/#{newer.display_id}/primary", headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(ticket.reload.conversation).to eq(newer)
      expect(ticket.extra_conversations).to contain_exactly(extra, primary)
      expect(ticket.case_events.conversation_link.last.payload).to include('primary_changed' => true)
    end

    it 'la principal no se vuelve a hacer principal' do
      post "#{base}/#{primary.display_id}/primary", headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  it 'no deja dos casos abiertos de la misma clase en una conversación' do
    conversation = create(:conversation, account: account, contact: contact)
    CaseTicket.create!(account: account, title: 'Otra falla', contact: contact, case_type: soporte,
                       conversation: conversation)
    link(conversation_id: conversation.display_id)

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('ya tiene el caso')
  end

  it 'sí deja un caso de otra clase en la misma conversación' do
    conversation = create(:conversation, account: account, contact: contact)
    CaseTicket.create!(account: account, title: 'Licencias', contact: contact, case_type: venta,
                       conversation: conversation)
    link(conversation_id: conversation.display_id)

    expect(response).to have_http_status(:created)
  end

  it 'con una bandeja reusa la conversación abierta del contacto en ella' do
    conversation = create(:conversation, account: account, contact: contact, status: :open)
    expect { link(inbox_id: conversation.inbox_id) }.not_to change(Conversation, :count)

    expect(response).to have_http_status(:created)
    expect(ticket.reload.conversation).to eq(conversation)
  end

  it 'con una bandeja sin conversación abierta crea una nueva' do
    inbox = create(:inbox, account: account, channel: create(:channel_api, account: account))
    expect { link(inbox_id: inbox.id) }.to change(Conversation, :count).by(1)

    expect(response).to have_http_status(:created)
    expect(response.parsed_body['created']).to be(true)
    expect(ticket.reload.conversation.inbox).to eq(inbox)
  end

  it 'pide un contacto si el caso no tiene' do
    internal = CaseTicket.create!(account: account, title: 'Interno', case_type: soporte, origin: :internal,
                                  requester: admin)
    link({ conversation_id: 1 }, internal)

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('contacto')
  end
end
