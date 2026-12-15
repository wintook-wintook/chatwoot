# frozen_string_literal: true

require 'rails_helper'

# Dali — encontrar al cliente como lo dice el usuario y cotizarle al correcto (revisión de cotizar, 2026-12-10).
RSpec.describe Assistant::ClientSearch do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:tools) { Assistant::Tools.new(account: account, user: user, grant: Access::Grant.new(nil, nil), zone: Time.zone) }
  let(:delta) { account.organizations.create!(name: 'Constructora Delta') }
  let(:sureste) { account.organizations.create!(name: 'Grupo Sureste') }
  let!(:roberto) { create(:contact, account: account, name: 'Roberto Salinas', phone_number: '+5218112345678', organization: delta) }
  let!(:pedro) { create(:contact, account: account, name: 'Pedro', last_name: 'Ramírez Treviño', email: 'pedro.rt@correo.mx') }
  let!(:laura_m) { create(:contact, account: account, name: 'Laura Méndez') }
  let!(:laura_o) { create(:contact, account: account, name: 'Laura Ortiz') }
  let!(:jorge) { create(:contact, account: account, name: 'Jorge Lara', organization: sureste) }
  let!(:elena) { create(:contact, account: account, name: 'Elena Cruz', organization: sureste) }
  let!(:service) { account.catalog_items.create!(name: 'Mantenimiento', kind: :service, price: 1000, unit: 'servicio') }

  def search(query) = tools.call('search', { 'query' => query })[:result]

  def propose(contact, said, **turn)
    tools.turn = { question: said, said: said }.merge(turn)
    tools.call('propose_create_quote', { 'contact_id' => contact.id, 'items' => [{ 'catalog_item_id' => service.id, 'quantity' => 1 }] })
  end

  describe 'search' do
    it 'encuentra con el nombre al revés, el apellido en su campo, nombre + empresa o el teléfono con espacios' do
      expect(search('Salinas Roberto')[:contacts].pluck(:id)).to eq([roberto.id])
      expect(search('Pedro Ramírez')[:contacts].sole).to include(id: pedro.id, name: 'Pedro Ramírez Treviño')
      expect(search('Roberto de Constructora Delta')[:contacts].pluck(:id)).to eq([roberto.id])
      expect(search('81 1234 5678')[:contacts].pluck(:id)).to eq([roberto.id])
      expect(search('Fernando Quiroga')[:contacts]).to be_empty
    end

    it 'cada organización trae sus contactos, con el principal marcado' do
      sureste.update!(primary_contact: elena)
      org = search('Grupo Sureste')[:organizations].sole
      expect(org[:contacts].map { |c| c.slice(:id, :main) }).to contain_exactly({ id: elena.id, main: true }, { id: jorge.id })
    end
  end

  describe 'a quién se le cotiza' do
    it 'si el nombre les queda a varios, pide preguntar cuál; con el apellido o eligiendo de la lista, sí' do
      expect(propose(laura_o, 'cotízale a laura un mantenimiento')[:result][:error]).to include('Laura Méndez', 'pregúntale a cuál')
      expect(propose(laura_o, 'cotízale a laura un mantenimiento la de ortiz')[:proposal]).to be_present
      expect(propose(laura_o, 'la primera', clients: [laura_o.id, laura_m.id])[:proposal]).to be_present
    end

    it 'una palabra dentro de otra no cuenta («ana» en «mañana»)' do
      ana = create(:contact, account: account, name: 'Ana Ruiz')
      expect(propose(ana, 'cotiza un mantenimiento para mañana')[:result][:error]).to include('con qué cliente')
    end

    it 'por la empresa: su contacto principal sí; con varios y sin principal, que pregunte' do
      expect(propose(jorge, 'cotiza a grupo sureste un mantenimiento')[:result][:error]).to include('Elena Cruz')
      sureste.update!(primary_contact: jorge)
      expect(propose(jorge, 'cotiza a grupo sureste un mantenimiento')[:proposal]).to be_present
    end

    it 'por correo o teléfono, y el cliente de lo que está viendo (caso u organización con un contacto)' do
      expect(propose(pedro, 'cotiza a pedro.rt@correo.mx')[:proposal]).to be_present
      expect(propose(roberto, 'al 81 1234 5678')[:proposal]).to be_present
      ticket = CaseTicket.create!(account: account, title: 'Remodelación', contact: laura_m)
      expect(propose(laura_m, 'cotízale esto', context: { 'case_id' => ticket.id })[:proposal]).to be_present
      expect(propose(roberto, 'cotízales', context: { 'organization_id' => delta.id })[:proposal]).to be_present
    end

    it 'la tarjeta muestra el nombre con apellidos' do
      expect(propose(pedro, 'cotiza a pedro ramirez')[:proposal]['labels']['rows']).to include(['CLIENT', 'Pedro Ramírez Treviño'])
    end
  end

  describe 'las demás acciones con cliente (tarea, cita, nota, caso…)' do
    def act(name, args, said, **turn)
      tools.turn = { question: said, said: said }.merge(turn)
      tools.call(name, args)
    end

    it 'si el nombre les queda a varios, la tarea y la nota piden preguntar cuál; con el apellido, sí' do
      task = act('propose_task', { 'title' => 'Catálogo', 'contact_id' => laura_o.id }, 'tarea con laura: catálogo')
      expect(task[:result][:error]).to include('Laura Méndez')
      note = act('propose_note', { 'content' => 'Pidió descuento', 'contact_id' => jorge.id }, 'nota a grupo sureste: descuento')
      expect(note[:result][:error]).to include('Elena Cruz')
      ok = act('propose_meeting', { 'title' => 'Llamada', 'contact_id' => pedro.id, 'starts_at' => 1.day.from_now.strftime('%Y-%m-%dT10:00') },
               'agenda una llamada con pedro ramirez')
      expect(ok[:proposal]['labels']['target']).to eq('Pedro Ramírez Treviño')
    end

    it 'sin nombrarlo vale si lo trajo una lectura de este turno; si no, que pregunte; con caso no revisa' do
      blocked = act('propose_task', { 'title' => 'Llamar', 'contact_id' => roberto.id }, 'llámale al de las 10')
      expect(blocked[:result][:error]).to include('con qué cliente')
      tools.clients_now << { 'id' => roberto.id, 'name' => 'Roberto Salinas' }
      expect(tools.call('propose_task', { 'title' => 'Llamar', 'contact_id' => roberto.id })[:proposal]).to be_present
      ticket = CaseTicket.create!(account: account, title: 'Remodelación', contact: laura_m)
      expect(act('propose_task', { 'title' => 'Llamar', 'case_id' => ticket.id }, 'tarea en el caso')[:proposal]).to be_present
    end

    it 'no da de alta un contacto con un nombre que el usuario no dijo' do
      made_up = act('propose_create_contact', { 'name' => 'Cliente no encontrado', 'email' => 'x@y.mx' }, 'cotiza 2 faciales')
      expect(made_up[:result][:error]).to include('nombre del cliente nuevo')
      said = act('propose_create_contact', { 'name' => 'Fernando Quiroga', 'email' => 'fq@correo.mx' }, 'dalo de alta a fernando quiroga')
      expect(said[:proposal]).to be_present
    end
  end

  it 'no da de alta a quien ya existe con ese correo o teléfono' do
    result = tools.call('propose_create_contact', { 'name' => 'Robert Salinas', 'phone' => '81 1234 5678' })
    expect(result[:result][:error]).to include('Ya existe Roberto Salinas', "contact_id #{roberto.id}")
    expect(tools.call('propose_create_contact', { 'name' => 'Fer Q', 'email' => 'fq@correo.mx' })[:proposal]).to be_present
  end
end
