# frozen_string_literal: true

# Asistente (Dali) — «dame todas las conversaciones abiertas» (2026-12-07): my_conversations con whose = all (las de toda
# la empresa que el usuario ve) o unassigned (sin responsable). Con su permiso de Conversaciones y, si no administra, solo
# de sus bandejas. Cada una con su responsable; con all, cuántas tiene cada persona y cada bandeja. Se incluye en
# Assistant::ConversationTools.
module Assistant::TeamConversations
  TEAM_LIMIT = 30
  # Lo que sabe Dali (va en el prompt de Assistant::Chat).
  RULES = <<~RULES.chomp
    - «Todas las conversaciones abiertas», «las del equipo»: my_conversations whose=all filter=open (di el total y por
      persona); «sin responsable / sin asignar»: whose=unassigned filter=open. Lista todas las que traiga, con su
      responsable. Si trae `note`, dilo (su rol solo le deja ver las suyas).
  RULES

  private

  def team_request?(args) = %w[all unassigned].include?(args['whose'])

  # Con los permisos de su rol (Access::Grant#conversations, como la pantalla): sin acceso, nada; con «solo lo suyo»,
  # las suyas (y las sin asignar si puede tomarlas), y se le dice.
  def team_conversations(args)
    return { error: 'No tienes acceso a Conversaciones.' } unless @grant.allowed?(:conversations)

    scope = team_scope(args['whose'])
    # De todos: todas las abiertas, salvo que pida solo las que esperan respuesta.
    scope = scope.where.not(waiting_since: nil) if args['filter'] == 'unanswered'
    rows = scope.includes(:contact, :inbox, :assignee).order(Arel.sql('waiting_since ASC NULLS LAST'), last_activity_at: :desc)
                .limit(TEAM_LIMIT)
    result = { total: scope.count, conversations: rows.map { |c| inbox_row(c).merge(assignee: c.assignee&.name) } }
    result = result.merge(team_totals(scope)) if args['whose'] == 'all'
    result[:note] = 'Con tu rol solo ves tus conversaciones (y las sin asignar si puedes tomarlas).' if @grant.own?(:conversations)
    remember_listed(result[:conversations])
    result
  end

  def team_scope(whose)
    scope = customer_conversations.open
    scope = scope.where(inbox_id: InboxMember.where(user_id: @user.id).select(:inbox_id)) unless @grant.admin?
    whose == 'unassigned' ? scope.where(assignee_id: nil) : scope
  end

  def team_totals(scope)
    names = User.where(id: scope.distinct.pluck(:assignee_id)).pluck(:id, :name).to_h
    { by_assignee: scope.group(:assignee_id).count.transform_keys { |id| names[id] || 'Sin asignar' },
      by_inbox: scope.joins(:inbox).group('inboxes.name').count }
  end
end
