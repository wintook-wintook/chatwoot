# frozen_string_literal: true

require 'rails_helper'

# Plan-Roles-Permisos P1 — el candado va en el servidor: áreas, «solo lo suyo»,
# reasignar, montos y dashboards.
RSpec.describe 'Roles y permisos — alcance en el servidor' do
  let(:account) { create(:account) }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:agent)   { create(:user, account: account, role: :agent) }
  let(:other)   { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account) }
  let(:venta)   { CaseType.create!(account: account, name: 'Venta', color: '#8b5cf6', case_class: :commercial) }
  let(:soporte) { CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6') }
  let(:base)    { "/api/v1/accounts/#{account.id}" }

  def give_role(user, key)
    role = AccessRole.for_account(account).find { |r| r.key == key }
    account.account_users.find_by(user: user).update!(access_role: role)
  end

  def ticket(type, assignee, attrs = {})
    CaseTicket.create!({ account: account, title: 'Caso', contact: contact, case_type: type, assignee: assignee }.merge(attrs))
  end

  def ids_for(user, params = {})
    get "#{base}/case_tickets", params: params, headers: user.create_new_auth_token, as: :json
    response.parsed_body['case_tickets'].pluck('id')
  end

  describe 'roles de la cuenta' do
    it 'crea las 5 plantillas una sola vez y un agente sin rol cuenta como Supervisor' do
      expect(AccessRole.for_account(account).map(&:key)).to eq(%w[supervisor seller technician viewer distributor])
      expect { AccessRole.for_account(account) }.not_to change(AccessRole, :count)

      grant = Access::Grant.for(account.account_users.find_by(user: agent))
      expect(grant.role_key).to eq('supervisor')
      expect(grant.level(:sales)).to eq('all')
    end

    it '«Restaurar como venía» regresa la plantilla' do
      seller = AccessRole.for_account(account).find { |r| r.key == 'seller' }
      seller.update!(areas: seller.areas.merge('service' => 'all'))
      seller.restore!
      expect(seller.reload.area_level(:service)).to eq('none')
    end
  end

  describe 'casos' do
    let!(:my_sale)        { ticket(venta, agent) }
    let!(:other_sale)     { ticket(venta, other) }
    let!(:unassigned)     { ticket(venta, nil) }
    let!(:support_case)   { ticket(soporte, agent) }

    it 'el Supervisor (y el admin) ven todo' do
      expect(ids_for(agent)).to contain_exactly(my_sale.id, other_sale.id, unassigned.id, support_case.id)
      expect(ids_for(admin)).to contain_exactly(my_sale.id, other_sale.id, unassigned.id, support_case.id)
    end

    it 'el Vendedor ve solo sus oportunidades y las sin asignar, nada de Servicio' do
      give_role(agent, 'seller')
      expect(ids_for(agent)).to contain_exactly(my_sale.id, unassigned.id)

      get "#{base}/case_tickets/#{other_sale.id}", headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:not_found)
    end

    it 'el Técnico no ve montos' do
      my_sale.update!(amount: 5000)
      give_role(agent, 'technician')
      expect(ids_for(agent)).to contain_exactly(support_case.id)

      AccessRole.for_account(account).find { |r| r.key == 'technician' }
                .update!(areas: AccessRole::DEFAULTS['technician']['areas'].merge('sales' => 'own'))
      get "#{base}/case_tickets/#{my_sale.id}", headers: agent.create_new_auth_token, as: :json
      expect(response.parsed_body['case_ticket']['amount']).to be_nil
    end

    it 'sin «reasignar» solo puede tomar para sí' do
      give_role(agent, 'seller')
      patch "#{base}/case_tickets/#{unassigned.id}/assign", params: { assignee_id: other.id },
                                                            headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)

      patch "#{base}/case_tickets/#{unassigned.id}/assign", params: { assignee_id: agent.id },
                                                            headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      expect(unassigned.reload.assignee_id).to eq(agent.id)
    end

    it 'Consulta no entra a los casos pero sí a los dashboards' do
      give_role(agent, 'viewer')
      get "#{base}/case_tickets", headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)

      get "#{base}/case_tickets/metrics", headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
    end
  end

  describe 'conversaciones' do
    let(:inbox) { create(:inbox, account: account) }
    let!(:mine)   { create(:conversation, account: account, inbox: inbox, assignee: agent) }
    let!(:theirs) { create(:conversation, account: account, inbox: inbox, assignee: other) }

    before { create(:inbox_member, user: agent, inbox: inbox) }

    it 'con «solo lo suyo» la lista y la URL directa no muestran las de otros' do
      give_role(agent, 'seller')
      get "#{base}/conversations", params: { assignee_type: 'all' }, headers: agent.create_new_auth_token, as: :json
      ids = response.parsed_body['data']['payload'].pluck('id')
      expect(ids).to include(mine.display_id)
      expect(ids).not_to include(theirs.display_id)

      get "#{base}/conversations/#{theirs.display_id}", headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)
    end

    describe 'con Conversaciones en «Ve todo (sin cambiar)» y no «Asignar a otra persona»' do
      let(:auth) { agent.create_new_auth_token }

      before do
        give_role(agent, 'seller')
        role = account.account_users.find_by(user: agent).access_role
        role.update!(areas: role.areas.merge('conversations' => 'view'), actions: role.actions.merge('reassign' => false))
      end

      it 've las de otros, pero no contesta, ni resuelve, ni etiqueta, ni asigna' do
        get "#{base}/conversations/#{theirs.display_id}", headers: auth, as: :json
        expect(response).to have_http_status(:ok)

        post "#{base}/conversations/#{theirs.display_id}/messages", params: { content: 'hola' }, headers: auth, as: :json
        expect(response).to have_http_status(:forbidden)
        post "#{base}/conversations/#{theirs.display_id}/toggle_status", params: { status: 'resolved' }, headers: auth, as: :json
        expect(response).to have_http_status(:forbidden)
        post "#{base}/conversations/#{theirs.display_id}/labels", params: { labels: ['x'] }, headers: auth, as: :json
        expect(response).to have_http_status(:forbidden)
        post "#{base}/conversations/#{theirs.display_id}/assignments", params: { assignee_id: agent.id }, headers: auth, as: :json
        expect(response).to have_http_status(:forbidden)
        expect(theirs.reload.assignee_id).to eq(other.id)
      end

      it 'en lote tampoco cambia ni asigna' do
        post "#{base}/bulk_actions", params: { type: 'Conversation', ids: [theirs.display_id], fields: { assignee_id: agent.id } },
                                     headers: auth, as: :json
        expect(response).to have_http_status(:forbidden)
        post "#{base}/bulk_actions", params: { type: 'Conversation', ids: [mine.display_id], fields: { status: 'resolved' } },
                                     headers: auth, as: :json
        expect(response).to have_http_status(:forbidden)
      end

      it 'sí filtra y marca como leída' do
        post "#{base}/conversations/filter", params: { payload: [] }, headers: auth, as: :json
        expect(response).not_to have_http_status(:forbidden)
        post "#{base}/conversations/#{theirs.display_id}/update_last_seen", headers: auth, as: :json
        expect(response).to have_http_status(:ok)
      end
    end

    it 'con «solo lo suyo» y sin «Asignar a otra persona», en lote solo toma para sí lo que puede ver' do
      give_role(agent, 'seller')
      auth = agent.create_new_auth_token
      unassigned = create(:conversation, account: account, inbox: inbox, assignee: nil)
      post "#{base}/bulk_actions", params: { type: 'Conversation', ids: [theirs.display_id], fields: { status: 'resolved' } },
                                   headers: auth, as: :json
      expect(response).to have_http_status(:forbidden)
      post "#{base}/bulk_actions", params: { type: 'Conversation', ids: [mine.display_id], fields: { assignee_id: other.id } },
                                   headers: auth, as: :json
      expect(response).to have_http_status(:forbidden)
      post "#{base}/bulk_actions", params: { type: 'Conversation', ids: [unassigned.display_id, mine.display_id],
                                             fields: { assignee_id: agent.id } }, headers: auth, as: :json
      expect(response).to have_http_status(:ok)
    end

    it 'Consulta no entra a Conversaciones' do
      give_role(agent, 'viewer')
      get "#{base}/conversations", headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)
    end
  end

  # 2026-12-15: con Clientes en «solo lo suyo» (Vendedor, Técnico, Distribuidor) los contactos de otros no se ven por
  # la URL directa, los filtros ni lo que cuelga de la ficha; lo que crea queda suyo (responsable fijo).
  describe 'contactos con «solo lo suyo»' do
    let(:inbox) { create(:inbox, account: account) }
    let!(:own_contact)   { create(:contact, account: account, name: 'Cliente Mío', owner_id: agent.id) }
    let!(:other_contact) { create(:contact, account: account, name: 'Cliente Ajeno', phone_number: '+5215550001111') }
    let(:auth) { agent.create_new_auth_token }

    before { give_role(agent, 'distributor') }

    it 'la ficha de otro no abre ni se edita por la URL directa' do
      get "#{base}/contacts/#{other_contact.id}", headers: auth, as: :json
      expect(response).to have_http_status(:forbidden)

      patch "#{base}/contacts/#{other_contact.id}", params: { name: 'Cambiado' }, headers: auth, as: :json
      expect(response).to have_http_status(:forbidden)
      expect(other_contact.reload.name).to eq('Cliente Ajeno')

      get "#{base}/contacts/#{own_contact.id}", headers: auth, as: :json
      expect(response).to have_http_status(:ok)
    end

    it 'lo que cuelga de la ficha de otro tampoco abre' do
      get "#{base}/contacts/#{other_contact.id}/owner", headers: auth, as: :json
      expect(response).to have_http_status(:forbidden)

      get "#{base}/contacts/#{own_contact.id}/owner", headers: auth, as: :json
      expect(response).to have_http_status(:ok)
    end

    it 'los filtros solo traen los suyos' do
      payload = [{ attribute_key: 'name', filter_operator: 'contains', values: ['Cliente'], query_operator: nil }]
      post "#{base}/contacts/filter", params: { payload: payload }, headers: auth, as: :json
      expect(response.parsed_body['payload'].pluck('id')).to eq([own_contact.id])
      expect(response.parsed_body['meta']['count']).to eq(1)
    end

    it 'sí abre el contacto de una conversación suya aunque no sea su responsable' do
      chat_contact = create(:contact, account: account)
      create(:conversation, account: account, inbox: inbox, contact: chat_contact, assignee: agent)
      get "#{base}/contacts/#{chat_contact.id}", headers: auth, as: :json
      expect(response).to have_http_status(:ok)
    end

    it 'sí abre el contacto de una tarea suya (desde Mi día)' do
      task_contact = create(:contact, account: account)
      CaseTask.create!(account: account, contact: task_contact, title: 'Llamar', assignee: agent, requester: agent)
      get "#{base}/contacts/#{task_contact.id}", headers: auth, as: :json
      expect(response).to have_http_status(:ok)
    end

    it 'el contacto que crea queda suyo y lo sigue viendo en su lista' do
      post "#{base}/contacts", params: { name: 'Prospecto Nuevo', phone_number: '+5215550002222' }, headers: auth, as: :json
      expect(response).to have_http_status(:ok)
      created = account.contacts.find_by(name: 'Prospecto Nuevo')
      expect(created.owner_id).to eq(agent.id)

      get "#{base}/contacts", headers: auth, as: :json
      expect(response.parsed_body['payload'].pluck('id')).to include(created.id)
    end

    it 'si el cliente ya está con otra persona le dice que lo pida, sin enseñar sus datos' do
      post "#{base}/contacts", params: { name: 'Otro', phone_number: '+5215550001111' }, headers: auth, as: :json
      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body['message']).to eq(I18n.t('access_roles.contact_taken'))
      expect(response.body).not_to include('Cliente Ajeno')
    end

    it 'no puede quitarse ni pasar a otro el responsable fijo que se le puso solo' do
      post "#{base}/contacts", params: { name: 'Suyo', phone_number: '+5215550003333' }, headers: auth, as: :json
      created = account.contacts.find_by(name: 'Suyo')

      patch "#{base}/contacts/#{created.id}/owner", params: { owner_id: other.id }, headers: auth, as: :json
      expect(response).to have_http_status(:forbidden)
      patch "#{base}/contacts/#{created.id}/owner", params: { owner_id: '' }, headers: auth, as: :json
      expect(response).to have_http_status(:forbidden)
      patch "#{base}/contacts/#{created.id}", params: { name: 'Suyo', owner_id: other.id }, headers: auth, as: :json
      expect(created.reload.owner_id).to eq(agent.id)
    end

    it 'el Vendedor también queda como responsable de lo que crea' do
      give_role(agent, 'seller')
      post "#{base}/contacts", params: { name: 'De vendedor' }, headers: auth, as: :json
      expect(account.contacts.find_by(name: 'De vendedor').owner_id).to eq(agent.id)
    end

    it 'con Clientes en «Todo» no se pone responsable y ve todos' do
      give_role(agent, 'supervisor')
      post "#{base}/contacts", params: { name: 'De supervisor' }, headers: auth, as: :json
      expect(account.contacts.find_by(name: 'De supervisor').owner_id).to be_nil

      get "#{base}/contacts/#{other_contact.id}", headers: auth, as: :json
      expect(response).to have_http_status(:ok)
    end
  end

  describe 'perfil' do
    it 'manda el rol, las áreas y las acciones al front' do
      give_role(agent, 'technician')
      get '/api/v1/profile', headers: agent.create_new_auth_token, as: :json
      access = response.parsed_body['accounts'].find { |a| a['id'] == account.id }['access']
      expect(access['role']).to eq('technician')
      expect(access['areas']['sales']).to eq('none')
      expect(access['actions']['see_amounts']).to be(false)
    end
  end
end
