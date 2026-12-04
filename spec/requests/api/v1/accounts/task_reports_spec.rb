# frozen_string_literal: true

require 'rails_helper'

# Reporte de cierre — ninguna tarea se concluye a mano sin decir qué se hizo.
RSpec.describe 'Task Reports API' do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:organization) { Organization.create!(account: account, name: 'Acme') }
  let(:contact) { create(:contact, account: account, organization_id: organization.id) }
  let(:ticket) { CaseTicket.create!(account: account, contact: contact, title: 'Caso', organization_id: organization.id) }
  let(:api) { "/api/v1/accounts/#{account.id}" }
  let(:headers) { agent.create_new_auth_token }
  let(:task) { CaseTask.create!(account: account, case_ticket: ticket, title: 'Llamar', assignee: agent) }
  let(:loose) { CaseTask.create!(account: account, contact: contact, title: 'Sin caso', assignee: agent, requester: agent) }
  let(:meeting) do
    CaseMeeting.create!(account: account, case_ticket: ticket, title: 'Visita', organizer: agent, starts_at: 1.hour.from_now,
                        ends_at: 2.hours.from_now)
  end

  def report(item, type = 'task', extra = {})
    post "#{api}/task_reports", params: { item_type: type, item_id: item.id, content: 'Le llamé y aceptó', minutes: 30 }.merge(extra),
                                headers: headers
  end

  def activity(extra = {})
    post "#{api}/task_reports", params: { item_type: 'activity', title: 'Llamada', content: 'Confirmó la entrega', minutes: 20 }.merge(extra),
                                headers: headers
  end

  def conclude(item_task)
    patch "#{api}/case_tickets/#{ticket.id}/tasks/#{item_task.id}", params: { case_task: { status: 'done' } }, headers: headers, as: :json
  end

  describe 'concluir' do
    it 'sin reporte no se concluye: tarea de caso, sin caso y tarea agendada' do
      conclude(task)
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['report_required']).to be(true)
      expect(task.reload).to be_pending

      patch "#{api}/quick_tasks/#{loose.id}", params: { status: 'done' }, headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_entity)

      patch "#{api}/case_tickets/#{ticket.id}/meetings/#{meeting.id}/hold", params: { status: 'held' }, headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(meeting.reload).to be_scheduled
    end

    it 'orden de trabajo: desde Tareas o el caso pide reporte; palomeada en la lista de Mi ruta, no' do
      order_type = CaseType.create!(account: account, name: 'Mantenimiento', color: '#0d9488', case_class: :work_order)
      order = CaseTicket.create!(account: account, contact: contact, title: 'Orden', case_type: order_type)
      first = CaseTask.create!(account: account, case_ticket: order, title: 'Hacer reporte de ventas', assignee: agent)
      second = CaseTask.create!(account: account, case_ticket: order, title: 'Cambiar filtro', assignee: agent)
      url = ->(t) { "#{api}/case_tickets/#{order.id}/tasks/#{t.id}" }

      patch url.call(first), params: { case_task: { status: 'done' } }, headers: headers, as: :json
      expect(response.parsed_body['report_required']).to be(true)
      expect(first.reload).to be_pending

      patch url.call(second), params: { case_task: { status: 'done' }, service_checklist: true }, headers: headers, as: :json
      expect(second.reload).to be_done

      # La bandera no salta el reporte fuera de una orden de trabajo.
      patch "#{api}/case_tickets/#{ticket.id}/tasks/#{task.id}", params: { case_task: { status: 'done' }, service_checklist: true },
                                                                 headers: headers, as: :json
      expect(task.reload).to be_pending
    end

    it 'con reporte se concluye, lo cierra y entra a la bitácora del caso' do
      outcome = TaskOutcome.ensure_defaults_for(account).first
      report(task, 'task', task_outcome_id: outcome.id)
      expect(response).to have_http_status(:created)
      expect(TaskReport.last.closed_at).to be_nil

      conclude(task)

      expect(task.reload).to be_done
      expect(TaskReport.last).to have_attributes(outcome_label: 'Logrado', contact_id: contact.id, organization_id: organization.id,
                                                 case_ticket_id: ticket.id)
      expect(TaskReport.last.closed_at).to be_present
    end

    it 'en la bitácora del caso entra como reporte, no como nota' do
      report(task)
      conclude(task)

      logged = ticket.case_events.find_by(event_type: :task_reported, case_task_id: task.id)
      expect(logged.payload).to include('kind' => 'task_report')
      expect(logged.payload['content']).to include('Le llamé y aceptó')
      expect(ticket.case_events.where(event_type: :internal_note)).to be_empty
    end

    it 'la tarea agendada también, y «no asistió» igual' do
      report(meeting, 'meeting')
      patch "#{api}/case_tickets/#{ticket.id}/meetings/#{meeting.id}/hold", params: { status: 'no_show' }, headers: headers, as: :json

      expect(meeting.reload).to be_no_show
      expect(meeting.task_reports.closed.count).to eq(1)
    end

    it 'la tarea sin caso conserva su contacto y organización en el reporte' do
      report(loose)
      patch "#{api}/quick_tasks/#{loose.id}", params: { status: 'done' }, headers: headers, as: :json

      expect(loose.reload).to be_done
      expect(TaskReport.last).to have_attributes(case_ticket_id: nil, contact_id: contact.id, organization_id: organization.id)
    end

    it 'lo que se concluye solo no pide reporte' do
      task.update!(status: :done)

      expect(task.reload).to be_done
    end

    it 'exige qué se hizo' do
      post "#{api}/task_reports", params: { item_type: 'task', item_id: task.id, content: '  ', minutes: 30 }, headers: headers

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'reabrir conserva el reporte y al volver a concluir pide uno nuevo' do
      report(task)
      conclude(task)
      patch "#{api}/case_tickets/#{ticket.id}/tasks/#{task.id}", params: { case_task: { status: 'pending' } }, headers: headers, as: :json

      conclude(task)
      expect(response).to have_http_status(:unprocessable_entity)

      report(task)
      conclude(task)
      expect(task.reload).to be_done
      expect(task.task_reports.closed.count).to eq(2)
    end

    it 'reintentar sin concluir deja un solo reporte pendiente' do
      2.times { report(task) }

      expect(task.task_reports.count).to eq(1)
    end

    it 'si el «concluir» falló, el reporte pendiente se reusa (mismo registro, con lo nuevo)' do
      report(task)
      first_id = TaskReport.last.id
      post "#{api}/task_reports", params: { item_type: 'task', item_id: task.id, content: 'Segundo intento', minutes: 15 },
                                  headers: headers

      expect(task.task_reports.pluck(:id)).to eq([first_id])
      expect(task.task_reports.first).to have_attributes(content: 'Segundo intento', minutes: 15, closed_at: nil)

      conclude(task)
      expect(task.task_reports.closed.count).to eq(1)
    end

    it 'si la tarea ya está concluida, el reporte nace cerrado y se ve en la lista' do
      task.update_columns(status: CaseTask.statuses[:done]) # rubocop:disable Rails/SkipsModelValidations
      report(task)

      expect(TaskReport.last.closed_at).to be_present
      get "#{api}/task_reports", params: { case_task_id: task.id }, headers: headers
      expect(response.parsed_body['task_reports'].size).to eq(1)
    end

    it 'guarda la evidencia' do
      file = fixture_file_upload(Rails.root.join('spec/assets/avatar.png'), 'image/png')
      report(task, 'task', evidence: [file])
      conclude(task)

      get "#{api}/task_reports", params: { case_task_id: task.id }, headers: headers
      expect(response.parsed_body['task_reports'].first['evidence'].first['name']).to eq('avatar.png')
    end

    it 'no se reporta la tarea de otro sin poder ver su caso' do
      role = AccessRole.for_account(account).find { |r| r.key == 'technician' }
      role.update!(areas: role.areas.merge('sales' => 'own', 'service' => 'own', 'agenda' => 'own'))
      account.account_users.find_by(user: agent).update!(access_role: role)
      ajena = CaseTask.create!(account: account, title: 'Ajena', assignee: admin)

      report(ajena)

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'consultar' do
    before do
      report(loose)
      patch "#{api}/quick_tasks/#{loose.id}", params: { status: 'done' }, headers: headers, as: :json
    end

    it 'sale en el contacto y en la organización' do
      [{ contact_id: contact.id }, { organization_id: organization.id }].each do |filter|
        get "#{api}/task_reports", params: filter, headers: admin.create_new_auth_token
        expect(response.parsed_body['task_reports'].pluck('title')).to eq(['Sin caso'])
      end
    end

    it 'el supervisor filtra por persona y fechas' do
      auth = admin.create_new_auth_token
      get "#{api}/task_reports", params: { user_id: agent.id, from: 1.day.ago.to_date, to: Time.zone.today }, headers: auth
      expect(response.parsed_body['meta']['count']).to eq(1)

      get "#{api}/task_reports", params: { user_id: admin.id }, headers: auth
      expect(response.parsed_body['meta']['count']).to eq(0)
    end

    it 'con Agenda en «solo lo suyo» ve solo los propios' do
      role = AccessRole.for_account(account).find { |r| r.key == 'technician' }
      role.update!(areas: role.areas.merge('agenda' => 'own'))
      otro = create(:user, account: account, role: :agent)
      account.account_users.find_by(user: otro).update!(access_role: role)

      get "#{api}/task_reports", headers: otro.create_new_auth_token

      expect(response.parsed_body['task_reports']).to eq([])
    end
  end

  describe 'avance de una tarea (sin completarla)' do
    let(:tasks_url) { "#{api}/case_tickets/#{ticket.id}/tasks" }

    it 'nace cerrado, la tarea sigue pendiente y entra a la actividad como reporte, no como nota' do
      task.update!(estimated_minutes: 60)
      report(task, 'task', progress: true)

      expect(response.parsed_body['task_report']['kind']).to eq('progress')
      expect(task.reload).to be_pending
      expect(TaskReport.last).to have_attributes(progress: true, case_task_id: task.id, minutes: 30, closed_at: be_present)
      logged = ticket.case_events.find_by(event_type: :task_reported, case_task_id: task.id)
      expect(logged.payload).to include('kind' => 'progress', 'minutes' => 30, 'sequence' => task.sequence)
      expect(logged.payload['content']).to include(I18n.t('task_reports.progress_note_title', title: 'Llamar'))
      expect(ticket.time_entries.sum(:minutes)).to eq(30)
    end

    it 'la tarea cuenta sus reportes (no sus notas) y propone lo que falta de lo estimado' do
      task.update!(estimated_minutes: 60)
      report(task, 'task', progress: true)

      get tasks_url, headers: headers
      row = response.parsed_body['case_tasks'].find { |t| t['id'] == task.id }
      expect(row).to include('notes_count' => 0, 'reports_count' => 1)

      get "#{api}/task_reports/suggestion", params: { item_type: 'task', item_id: task.id }, headers: headers
      expect(response.parsed_body['minutes']).to eq(30) # 60 estimados − 30 de avance
    end

    it 'no cuenta como el reporte de cierre: al concluir se sigue pidiendo' do
      report(task, 'task', progress: true)
      conclude(task)
      expect(response.parsed_body['report_required']).to be(true)

      report(task)
      conclude(task)
      expect(task.reload).to be_done
      expect(task.task_reports.closed.pluck(:progress)).to contain_exactly(true, false)
    end

    it 'solo de una tarea pendiente y que no sea del cliente' do
      task.update!(status: :cancelled)
      report(task, 'task', progress: true)
      expect(response).to have_http_status(:unprocessable_entity)

      client = CaseTask.create!(account: account, case_ticket: ticket, title: 'Firmar', audience: :client)
      report(client, 'task', progress: true)
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'la lista de tareas para la ventana: las del caso, o sin caso las rápidas del cliente' do
      task
      loose
      CaseTask.create!(account: account, case_ticket: ticket, title: 'Firmar', audience: :client)
      get "#{api}/agenda_items/tasks", params: { case_ticket_id: ticket.id }, headers: headers
      expect(response.parsed_body['tasks'].pluck('title')).to eq(['Llamar'])

      get "#{api}/agenda_items/tasks", params: { contact_id: contact.id }, headers: headers
      expect(response.parsed_body['tasks'].pluck('title')).to eq(['Sin caso'])
    end
  end

  describe 'actividad reportada (sin tarea)' do
    it 'con caso nace cerrada, toma el cliente del caso y entra a su actividad' do
      activity(case_ticket_id: ticket.id)

      expect(response).to have_http_status(:created)
      expect(response.parsed_body['task_report']['kind']).to eq('activity')
      expect(TaskReport.last).to have_attributes(title: 'Llamada', case_task_id: nil, case_ticket_id: ticket.id,
                                                 contact_id: contact.id, organization_id: organization.id)
      expect(TaskReport.last.closed_at).to be_present
      note = ticket.case_events.where(event_type: :task_reported).last
      expect(note.payload).to include('kind' => 'activity_report')
      expect(note.payload['content']).to include(I18n.t('task_reports.activity_note_title', title: 'Llamada'), 'Confirmó la entrega')
    end

    it 'con contacto sale también en su organización; con la hora en que se hizo' do
      done = 2.hours.ago.change(usec: 0)
      activity(contact_id: contact.id, done_at: done.iso8601)

      get "#{api}/task_reports", params: { organization_id: organization.id }, headers: headers
      row = response.parsed_body['task_reports'].first
      expect(row).to include('title' => 'Llamada', 'kind' => 'activity')
      expect(Time.zone.parse(row['created_at'])).to eq(done)
    end

    it 'sin cliente es interna y no admite fecha futura' do
      activity(done_at: 2.days.from_now.iso8601)

      expect(TaskReport.last).to have_attributes(case_ticket_id: nil, contact_id: nil, organization_id: nil, user_id: agent.id)
      expect(TaskReport.last.created_at).to be <= Time.current
    end

    it 'exige título y qué se hizo' do
      expect do
        activity(title: ' ')
        expect(response).to have_http_status(:unprocessable_entity)

        activity(content: ' ')
        expect(response).to have_http_status(:unprocessable_entity)
      end.not_to change(TaskReport, :count)
    end

    it 'no se liga a un caso que la persona no puede ver' do
      role = AccessRole.for_account(account).find { |r| r.key == 'technician' }
      role.update!(areas: role.areas.merge('sales' => 'own', 'service' => 'own'))
      account.account_users.find_by(user: agent).update!(access_role: role)
      ticket.update!(assignee: admin) # de otro: no lo ve

      expect { activity(case_ticket_id: ticket.id) }.not_to change(TaskReport, :count)
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'tiempo dedicado' do
    it 'por omisión es obligatorio; con el ajuste apagado, no' do
      report(task, 'task', minutes: '')
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['minutes_required']).to be(true)

      patch "#{api}/task_outcomes/settings", params: { require_minutes: false }, headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body['require_minutes']).to be(false)

      report(task, 'task', minutes: '')
      expect(response).to have_http_status(:created)
    end

    it 'solo quien tiene Ajustes cambia el ajuste' do
      role = AccessRole.for_account(account).find { |r| r.key == 'technician' }
      account.account_users.find_by(user: agent).update!(access_role: role)

      patch "#{api}/task_outcomes/settings", params: { require_minutes: false }, headers: headers, as: :json

      expect(response).to have_http_status(:forbidden)
      expect(TaskReport.minutes_required?(account.reload)).to be(true)
    end

    it 'al concluir, el tiempo del reporte suma a las horas reales del caso, una sola vez' do
      report(task, 'task', minutes: 90)
      conclude(task)

      entry = ticket.time_entries.report.sole
      expect(entry).to have_attributes(minutes: 90, user_id: agent.id, task_report_id: TaskReport.last.id)
      expect(ticket.reload.actual_hours.to_f).to eq(1.5)

      TaskReport.last.send(:log_time)
      expect(ticket.time_entries.count).to eq(1)
    end

    it 'la actividad con caso también suma; sin caso, no deja entrada' do
      activity(case_ticket_id: ticket.id, minutes: 30)
      activity(contact_id: contact.id, minutes: 45)

      expect(ticket.reload.actual_hours.to_f).to eq(0.5)
      expect(CaseTimeEntry.where(task_report_id: TaskReport.last.id)).to be_empty
    end

    it 'propone lo estimado de la tarea y lo planeado de la tarea agendada' do
      task.update!(estimated_minutes: 40)
      get "#{api}/task_reports/suggestion", params: { item_type: 'task', item_id: task.id }, headers: headers
      expect(response.parsed_body).to include('minutes' => 40, 'required' => true)

      get "#{api}/task_reports/suggestion", params: { item_type: 'meeting', item_id: meeting.id }, headers: headers
      expect(response.parsed_body['minutes']).to eq(60)
    end

    it 'la lista trae el total y los minutos por persona' do
      activity(minutes: 20)
      activity(minutes: 40)

      get "#{api}/task_reports", params: { user_id: agent.id }, headers: headers
      meta = response.parsed_body['meta']
      expect(meta['total_minutes']).to eq(60)
      expect(meta['by_user']).to eq([{ 'id' => agent.id, 'name' => agent.name, 'minutes' => 60 }])
      expect(response.parsed_body['task_reports'].pluck('minutes')).to eq([40, 20])
    end
  end

  describe 'catálogo' do
    it 'nace con los cuatro resultados, y solo quien tiene Ajustes lo cambia' do
      get "#{api}/task_outcomes", headers: headers
      expect(response.parsed_body['task_outcomes'].pluck('label')).to eq(['Logrado', 'No contestó', 'Reprogramar', 'No se pudo'])

      role = AccessRole.for_account(account).find { |r| r.key == 'technician' }
      account.account_users.find_by(user: agent).update!(access_role: role)
      post "#{api}/task_outcomes", params: { task_outcome: { label: 'Nuevo' } }, headers: headers, as: :json
      expect(response).to have_http_status(:forbidden)

      post "#{api}/task_outcomes", params: { task_outcome: { label: 'Vendido' } }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:created)
    end
  end
end
