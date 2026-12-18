# frozen_string_literal: true

require 'rails_helper'

# «Pendientes» del contacto y de la organización (2026-12-11): la línea de qué onda (client_pending), la lista
# de la bandeja con contact_id / organization_id (la organización junta lo de sus contactos) y sus series.
RSpec.describe 'Pendientes del contacto y de la organización' do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:organization) { Organization.create!(account: account, name: 'Acme') }
  let(:contact) { create(:contact, account: account, organization: organization) }
  let(:stranger) { create(:contact, account: account) }
  let(:case_type) { CaseType.create!(account: account, name: 'Soporte', color: '#3b82f6') }
  # Caso del contacto sin la organización puesta: la organización lo junta por su contacto.
  let(:ticket) { CaseTicket.create!(account: account, contact: contact, case_type: case_type, title: 'Caso') }
  let(:headers) { admin.create_new_auth_token }

  before do
    ticket.update_columns(organization_id: nil) # rubocop:disable Rails/SkipsModelValidations
    task = ->(attrs) { CaseTask.create!({ account: account, title: 'Tarea', assignee: admin }.merge(attrs)) }
    task.call(case_ticket: ticket, title: 'Vencida', due_at: 2.days.ago)
    task.call(case_ticket: ticket, title: 'Próxima', due_at: 5.days.from_now)
    task.call(case_ticket: ticket, title: 'Sin fecha', due_at: nil)
    task.call(case_ticket: ticket, title: 'Hecha', due_at: 1.day.ago, status: 'done')
    task.call(case_ticket: nil, contact: contact, title: 'Suelta', due_at: 3.days.from_now)
    task.call(case_ticket: nil, contact: stranger, title: 'De otro', due_at: 1.day.ago)
    ticket.case_tasks.create!(account: account, title: 'Que mande su CSF', audience: :client)
    CaseMeeting.create!(account: account, case_ticket: ticket, title: 'Visita', organizer: admin,
                        starts_at: 2.days.from_now, ends_at: 2.days.from_now + 1.hour, status: 'scheduled')
    TaskRecurrence.create!(account: account, user: admin, assignee: admin, title: 'Llamar cada mes', contact: contact,
                           starts_on: Date.current, time_zone: 'America/Mexico_City', unit: 'month')
  end

  def pending(params)
    get "/api/v1/accounts/#{account.id}/case_tasks/client_pending", params: params.merge(tz: 'UTC'), headers: headers
    response.parsed_body['pending']
  end

  it 'cuenta lo del contacto: sus casos y lo suyo sin caso, sin lo concluido ni lo de otros' do
    data = pending(contact_id: contact.id)

    expect(data).to include('overdue' => 1, 'upcoming' => 2, 'no_due' => 1, 'meetings' => 1, 'client_waiting' => 1,
                            'recurring' => 1, 'total' => 6)
    expect(data['next']).to include('title' => 'Visita', 'kind' => 'meeting')
  end

  it 'la organización junta lo de sus contactos aunque el caso no tenga la organización' do
    expect(pending(organization_id: organization.id)).to include('overdue' => 1, 'upcoming' => 2, 'total' => 6)
  end

  it 'la lista de la bandeja de la organización trae lo de su contacto' do
    get "/api/v1/accounts/#{account.id}/case_tasks", params: { organization_id: organization.id, assignee_id: 'all' },
                                                     headers: headers
    titles = response.parsed_body['case_tasks'].pluck('title')

    expect(titles).to include('Vencida', 'Suelta', 'Visita', 'Que mande su CSF')
    expect(titles).not_to include('Hecha', 'De otro')
  end

  it 'las series que se repiten del cliente' do
    get "/api/v1/accounts/#{account.id}/task_recurrences", params: { organization_id: organization.id }, headers: headers

    expect(response.parsed_body['task_recurrences'].pluck('title')).to eq(['Llamar cada mes'])
  end

  it 'sin cliente no cuenta nada' do
    expect(pending({})).to eq({})
  end
end
