# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-DOCS-MES — cada mes le pide al cliente los documentos que manda (y una sola vez los
# de «una vez»): un caso «Documentos de <mes>» por cliente y periodo, con una tarea del cliente por documento (se sube
# en su portal /cliente, con los recordatorios de siempre: ClientTasks::ReminderJob) y un aviso con la liga del portal.
# Idempotente: document_requests.last_period y, en el caso, metadata['document_requests'] = { 'key', 'tasks' }.
#   DocumentRequests::Generator.new(account).call('2026-12') → casos creados o completados
class DocumentRequests::Generator
  META = 'document_requests'

  def initialize(account, user: nil)
    @account = account
    @user = user
  end

  def call(period)
    due = DocumentRequest.where(account_id: @account.id).active.includes(:organization, :contact).select { |r| r.due?(period) }
    due.group_by(&:client_key).filter_map { |key, requests| ask!(key, requests, period) }
  end

  def self.case_for(account, key, period)
    CaseTicket.where(account_id: account.id).where("metadata -> '#{META}' ->> 'key' = ?", "#{key}:#{period}").order(:id).first
  end

  private

  def ask!(key, requests, period)
    contact = requests.filter_map(&:recipient).first
    return unless contact

    ticket = self.class.case_for(@account, key, period) || open_case(contact, key, period, requests.first)
    tasks = requests.map { |request| task!(ticket, request, period) }
    requests.each { |request| request.update!(last_period: period) }
    ClientTasks::Notifier.new(tasks.first, @user).call(:assigned) if tasks.any?
    ticket
  end

  def open_case(contact, key, period, request)
    owner = request.user || request.organization&.owner
    ticket = Cases::OrchestratorService.new(account: @account, contact: contact)
                                       .create_for_manual(title: "Documentos de #{month_name(period)}", case_type_id: support_type_id,
                                                          description: 'Lo que el cliente nos manda este mes (Pedir documentos al cliente).',
                                                          assignee_id: owner&.id)
    ticket.update!(metadata: ticket.metadata.to_h.merge(META => { 'key' => "#{key}:#{period}", 'tasks' => {} }))
    ticket
  end

  def task!(ticket, request, period)
    meta = ticket.reload.metadata.to_h[META].to_h
    existing = ticket.case_tasks.find_by(id: meta.dig('tasks', request.id.to_s))
    return existing if existing

    task = ticket.case_tasks.create!(task_attrs(ticket, request, period))
    meta['tasks'] = meta['tasks'].to_h.merge(request.id.to_s => task.id)
    ticket.update!(metadata: ticket.metadata.to_h.merge(META => meta))
    task
  end

  def task_attrs(ticket, request, period)
    { account: @account, audience: :client, requires_file: true, title: request.name.first(255),
      description: request.description.presence, due_at: due_at(request, period), position: ticket.case_tasks.count }
  end

  def due_at(request, period)
    first = Date.strptime(period, '%Y-%m')
    first.change(day: [request.day, first.end_of_month.day].min).in_time_zone.change(hour: 18)
  end

  def support_type_id
    @account.case_types.active.where(case_class: :support).order(:position, :id).pick(:id)
  end

  def month_name(period)
    date = Date.strptime(period, '%Y-%m')
    "#{I18n.t('date.month_names', locale: :es)[date.month]} #{date.year}"
  end
end
