# frozen_string_literal: true

# Asistente (Dali) — 2026-12-09: los casos abiertos (Assistant::CaseListToolDefinitions), con los permisos de quien
# pregunta (Access::Grant, como la pantalla). Abierto = sin resultado y no resuelto, cerrado ni cancelado.
module Assistant::CaseListTools
  CASE_LIST_LIMIT = 10
  DONE = %w[resolved closed cancelled].freeze
  CLASSES = %w[support commercial work_order project].freeze

  def tool_list_cases(args)
    scope = open_cases(args)
    rows = ordered(scope, args['order']).includes(:contact, :case_type, :case_type_column, :assignee).limit(CASE_LIST_LIMIT)
    { total: scope.count, by_class: by_class(scope), order: args['order'].presence || 'oldest',
      cases: rows.map { |t| list_row(t) } }
  end

  private

  def open_cases(args)
    scope = cases.where(outcome: nil).where.not(status: DONE)
    klass = args['case_class'].to_s.presence_in(CLASSES)
    scope = scope.joins(:case_type).where(case_types: { case_class: CaseType.case_classes[klass] }) if klass
    scope = scope.where(assignee_id: @user.id) if args['whose'] == 'mine'
    scope = scope.where(assignee_id: args['assignee_id']) if args['assignee_id'].present?
    scope
  end

  def ordered(scope, order)
    case order
    when 'newest' then scope.order(created_at: :desc)
    when 'overdue' then scope.where(due_at: ...Time.current).order(:due_at)
    else scope.order(:created_at)
    end
  end

  def by_class(scope)
    scope.joins(:case_type).group('case_types.case_class').count.transform_keys { |k| CaseType.case_classes.key(k) || k }
  end

  def list_row(ticket)
    case_ref(ticket).merge(stage: ticket.case_type_column&.label, assignee: ticket.assignee&.name,
                           opened: local(ticket.created_at), days_open: ((Time.current - ticket.created_at) / 1.day).floor,
                           due_at: local(ticket.due_at)).compact
  end
end
