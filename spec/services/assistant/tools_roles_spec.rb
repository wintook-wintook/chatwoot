# frozen_string_literal: true

require 'rails_helper'

# Dali con cada rol (revisión 2026-12-04): ve y hace lo mismo que el usuario en la pantalla, ni más.
RSpec.describe Assistant::Tools do # permisos por rol
  let(:account) { create(:account, locale: 'es') }
  let(:admin_user) { create(:user, account: account, role: :administrator) }
  let(:mariana) { create(:user, account: account, role: :agent, name: 'Mariana') }
  let(:contact) { create(:contact, account: account, name: 'Ferretería Norte') }

  def grant_for(user, role_key)
    role = AccessRole.for_account(account).find { |r| r.key == role_key }
    account.account_users.find_by(user: user).tap { |au| au.update!(access_role: role) }.access_grant
  end

  def tools(user, grant) = Assistant::Tools.new(account: account, user: user, grant: grant, zone: Time.zone)
  def executor(user, grant) = Assistant::Executor.new(account: account, user: user, grant: grant, zone: Time.zone)

  describe 'Consulta (solo Reportes)' do
    let(:grant) { grant_for(mariana, 'viewer') }
    let(:dali) { tools(mariana, grant) }

    it 'no ve contactos, ni su agenda, ni crea tareas sueltas; una lectura negada no tumba la plática' do
      expect(dali.call('get_contact', { 'contact_id' => contact.id })[:result][:error]).to be_present
      expect(dali.call('my_agenda', {})[:result][:error]).to include('no tiene la Agenda')
      expect(dali.call('propose_task', { 'title' => 'Llamar' })[:result][:error]).to include('Agenda')
      expect(dali.call('search_catalog', { 'query' => 'bomba' })[:result][:error]).to include('Catálogo')
    end

    it 'no le ofrece «Mi día», agendar ni anotar' do
      keys = Assistant::Capabilities.shortcuts(grant, account: account, user: mariana).pluck(:key)
      expect(keys).not_to include('today', 'meeting', 'note')
    end
  end

  describe 'Vendedor (solo lo suyo)' do
    let(:grant) { grant_for(mariana, 'seller') }
    let(:dali) { tools(mariana, grant) }

    it 'en la búsqueda corta solo salen sus organizaciones' do
      account.organizations.create!(name: 'Al Mayoreo', owner_id: admin_user.id)
      account.organizations.create!(name: 'Al Detalle', owner_id: mariana.id)
      found = dali.call('search', { 'query' => 'Al' })[:result][:organizations].pluck(:name)
      expect(found).to eq(['Al Detalle'])
    end

    it 'los contratos que vencen: solo los de sus clientes' do
      type = account.contract_types.create!(name: 'Póliza', default_term_months: 12)
      mine = create(:contact, account: account, name: 'Mío', owner_id: mariana.id)
      [[contact, 'Ajeno'], [mine, 'Suyo']].each do |client, title|
        account.contracts.create!(contact: client, contract_type: type, title: title, price: 100,
                                  starts_on: 11.months.ago.to_date, term_months: 12)
      end
      expect(dali.call('contracts_due', { 'days' => 60 })[:result][:ending].pluck(:title)).to eq(['Suyo'])
    end
  end

  it 'una nota en un caso cerrado no se guarda al confirmar' do
    ticket = CaseTicket.create!(account: account, title: 'Cerrado', contact: contact, assignee: admin_user)
    ticket.update_columns(status: CaseTicket.statuses[:closed]) # rubocop:disable Rails/SkipsModelValidations
    expect do
      executor(admin_user, Access::Grant.new(nil, nil)).call('note', { 'case_id' => ticket.id, 'content' => 'x' })
    end.to raise_error(Assistant::Executor::Refused)
  end

  it 'una conversación de una bandeja de la que no es miembro: ni la lee (como la pantalla)' do
    inbox = create(:inbox, account: account)
    conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
    dali = tools(mariana, grant_for(mariana, 'supervisor'))
    expect(dali.call('read_conversation', { 'conversation_id' => conversation.display_id })[:result][:error]).to include('no eres miembro')
    create(:inbox_member, inbox: inbox, user: mariana)
    expect(tools(mariana, grant_for(mariana, 'supervisor')).call('read_conversation',
                                                                 { 'conversation_id' => conversation.display_id })[:result][:error]).to be_nil
  end

  describe 'Distribuidor' do
    let(:grant) { grant_for(mariana, 'distributor') }
    let(:dali) { tools(mariana, grant) }

    it 'sin Contratos ni Venta en ruta (en su pantalla están escondidos)' do
      expect(dali.call('contracts_due', {})[:result].to_s).to include('Contratos')
      expect(dali.call('route_today', {})[:result][:error]).to include('Venta en ruta')
      keys = Assistant::Capabilities.shortcuts(grant, account: account, user: mariana).pluck(:key)
      expect(keys).not_to include('contracts', 'route_sales')
    end

    it 'la tarjeta de la cotización trae SU precio, no el general' do
      list = account.crm_lookups.create!(kind: :price_list, name: 'Precio distribuidor', for_distributors: true)
      item = account.catalog_items.create!(name: 'Bomba 1 HP', price: 1000, kind: :product)
      CatalogItemPrice.create!(account: account, catalog_item: item, price_list_id: list.id, price: 800)
      contact.update!(owner_id: mariana.id)
      result = dali.call('propose_create_quote', { 'contact_id' => contact.id,
                                                   'items' => [{ 'catalog_item_id' => item.id, 'quantity' => 2 }] })
      expect(result[:proposal]['labels']['items'].pluck('unit_price')).to eq([800.0])
    end
  end

  it 'sin «ver montos», el caso comercial sale sin monto' do
    role = AccessRole.for_account(account).find { |r| r.key == 'supervisor' }
    role.update!(actions: role.actions.merge('see_amounts' => false))
    type = CaseType.create!(account: account, name: 'Venta', color: '#000000', case_class: 'commercial')
    ticket = CaseTicket.create!(account: account, title: 'Venta grande', contact: contact, case_type: type, amount: 5000)
    commercial = tools(mariana, grant_for(mariana, 'supervisor')).call('get_case', { 'case_id' => ticket.id })[:result][:commercial]
    expect(commercial[:amount]).to be_nil
  end
end
