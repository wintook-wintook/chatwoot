# frozen_string_literal: true

# Plan-Organizador-Sectores F2 · C-DOCS-MES — qué documentos del mes ya mandó cada cliente y cuáles faltan.
#   DocumentRequests::Status.new(account).call('2026-12') → [{ key, name, case_id, docs: [{ id, name, state, due_at }] }]
#   state: missing (aún no se le pide) · pending (pedido) · sent (ya lo subió) · overdue (venció sin subirlo)
class DocumentRequests::Status
  def initialize(account, now: Time.current)
    @account = account
    @now = now
  end

  def call(period)
    requests = DocumentRequest.where(account_id: @account.id).active.includes(:organization, :contact).to_a
    rows = requests.group_by(&:client_key).map { |key, list| client_row(key, list, period) }
    rows.reject { |row| row[:docs].empty? }.sort_by { |row| row[:name].downcase }
  end

  private

  def client_row(key, list, period)
    ticket = DocumentRequests::Generator.case_for(@account, key, period)
    tasks = ticket ? ticket.case_tasks.index_by(&:id) : {}
    ids = ticket ? ticket.metadata.to_h.dig(DocumentRequests::Generator::META, 'tasks').to_h : {}
    { key: key, name: list.first.client_name, case_id: ticket&.id,
      docs: list.filter_map { |r| doc(r, tasks[ids[r.id.to_s]], period) } }
  end

  def doc(request, task, period)
    return if task.nil? && request.frequency == 'once' && request.last_period.present? && request.last_period != period

    { id: request.id, name: request.name, task_id: task&.id, due_at: task&.due_at&.iso8601, state: state(task) }
  end

  def state(task)
    return 'missing' unless task
    return 'sent' if task.done?

    task.due_at && task.due_at < @now ? 'overdue' : 'pending'
  end
end
