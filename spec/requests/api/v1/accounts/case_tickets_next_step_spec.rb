# frozen_string_literal: true

require 'rails_helper'

# La lista y el tablero dicen el siguiente paso de cada caso abierto (su tarea pendiente o
# tarea agendada más próxima) y marcan los que se quedaron sin continuidad.
RSpec.describe 'Case tickets: siguiente paso' do
  let(:account) { create(:account) }
  let!(:with_steps) { ticket('Con pasos') }
  let!(:overdue) { ticket('Vencido') }
  let!(:empty) { ticket('Sin nada') }
  let!(:closed) { ticket('Cerrado') }
  let(:admin)   { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account) }
  let(:soporte) { CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6') }
  let(:api)     { "/api/v1/accounts/#{account.id}/case_tickets" }

  def ticket(title)
    CaseTicket.create!(account: account, title: title, contact: contact, case_type: soporte, assignee: admin)
  end

  def list(params = {})
    get api, params: params, headers: admin.create_new_auth_token
    response.parsed_body['case_tickets'].index_by { |t| t['title'] }
  end

  before do
    CaseTask.create!(account: account, case_ticket: with_steps, title: 'Llamar', assignee: admin, due_at: 1.day.from_now)
    CaseMeeting.create!(account: account, case_ticket: with_steps, title: 'Visita', organizer: admin,
                        starts_at: 3.days.from_now, ends_at: 3.days.from_now + 1.hour)
    CaseTask.create!(account: account, case_ticket: overdue, title: 'Atrasada', assignee: admin, due_at: 2.days.ago)
    CaseTask.create!(account: account, case_ticket: empty, title: 'Hecha', assignee: admin, status: :done)
    CaseTask.create!(account: account, contact: contact, title: 'Suelta sin caso', assignee: admin)
    closed.update_columns(status: CaseTicket.statuses[:closed]) # rubocop:disable Rails/SkipsModelValidations
  end

  it 'trae lo más próximo, si está vencido, cuántos más, y «none» cuando no hay nada' do
    rows = list

    expect(rows['Con pasos']['next_step']).to include('kind' => 'task', 'overdue' => false, 'more' => 1)
    expect(rows['Vencido']['next_step']).to include('kind' => 'task', 'overdue' => true, 'more' => 0)
    expect(rows['Sin nada']['next_step']).to eq('kind' => 'none')
    expect(rows['Cerrado']['next_step']).to be_nil
  end

  it 'filtra los abiertos sin siguiente paso (aunque haya tareas sueltas sin caso)' do
    expect(list(next_step: 'none').keys).to eq(['Sin nada'])
  end

  it 'el detalle no lo trae (solo la lista y el tablero)' do
    get "#{api}/#{empty.id}", headers: admin.create_new_auth_token

    expect(response.parsed_body['case_ticket']).not_to have_key('next_step')
  end

  describe 'también cuentan (2026-12-04): tarea que se repite y agente contestando; no aplica a resueltos ni pospuestas' do
    let(:inbox) { create(:inbox, account: account) }

    def talk(case_ticket, status)
      conversation = create(:conversation, account: account, inbox: inbox, contact: contact)
      case_ticket.update!(conversation: conversation)
      AiFollowUp.create!(account: account, conversation: conversation, case_ticket: case_ticket, objective: 'Que confirme',
                         status: status, attempts: 1, max_attempts: 3)
    end

    before do
      TaskRecurrence.create!(account: account, user: admin, assignee: admin, case_ticket: ticket('Se repite'), title: 'Revisar bomba',
                             starts_on: 3.days.from_now.to_date, next_on: 3.days.from_now.to_date, time_zone: 'America/Mexico_City')
      talk(ticket('Con agente'), 'active')
      talk(ticket('Agente en pausa'), 'paused')
      ticket('Resuelto').update_columns(status: CaseTicket.statuses[:resolved]) # rubocop:disable Rails/SkipsModelValidations
      ticket('Pospuesta').update_columns(status: CaseTicket.statuses[:waiting_on_customer], postponed_until: 5.days.from_now.to_date) # rubocop:disable Rails/SkipsModelValidations
    end

    it 'la lista dice «recurring» o «agent»; resueltos y pospuestas no aplican' do
      rows = list
      expect(rows['Se repite']['next_step']).to include('kind' => 'recurring', 'overdue' => false)
      expect(rows['Con agente']['next_step']).to include('kind' => 'agent')
      expect(rows['Agente en pausa']['next_step']).to eq('kind' => 'none')
      expect(rows['Resuelto']['next_step']).to be_nil
      expect(rows['Pospuesta']['next_step']).to be_nil
    end

    it 'el filtro y la auditoría de Reglas de uso usan la misma regla' do
      expect(list(next_step: 'none').keys).to contain_exactly('Sin nada', 'Agente en pausa')
      failing = Cases::NextSteps.without_next_step(account.case_tickets.where(assignee_id: admin.id)).pluck(:title)
      expect(failing).to contain_exactly('Sin nada', 'Agente en pausa')
    end
  end
end
