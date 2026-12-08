# frozen_string_literal: true

# Escalamiento — lo que se hace al llegar a un nivel:
#   1  aviso al responsable (sin responsable: a los del equipo de la conversación o de la bandeja)
#   2  aviso a quien atiende lo escalado (persona o equipo) y, si reassign, se le asigna; etiqueta «escalada»
# Un contacto con responsable fijo no se reasigna (ContactOwnerAssignment se la regresaría): solo se avisa.
# Cada aviso: Notification conversation_escalation (campanita + push siempre), línea de actividad y un ReportingEvent
# «conversation_escalated» (value = nivel, user_id = el responsable que tenía) para el reporte.
class Conversations::Escalation::Actions
  MAX_PEOPLE = 10
  LABEL = 'escalada'

  # step: { level:, minutes:, from:, ai_stalled: }
  def initialize(conversation, inbox:, config:, step:)
    @conversation = conversation
    @inbox = inbox
    @config = config
    @level, @minutes, @from = step.values_at(:level, :minutes, :from)
    @ai_stalled = step[:ai_stalled]
  end

  def call
    previous = @conversation.assignee
    people = @level >= 2 ? escalate : responsible_people
    people = people.uniq.first(MAX_PEOPLE)
    meta = meta_for(previous, people)
    people.each { |user| notify(user, meta) }
    note(meta, people)
    record(previous)
    people
  end

  private

  def responsible_people
    return [@conversation.assignee] if @conversation.assignee
    return in_inbox(@conversation.team.members) if @conversation.team

    @inbox.members.to_a
  end

  def escalate
    @reassigned = false
    people = target_people
    reassign if @config['reassign'] && !fixed_owner?
    @conversation.add_labels([LABEL]) unless @conversation.label_list.include?(LABEL)
    people.presence || responsible_people
  end

  def target_people
    if @config['target_type'] == 'team'
      team = @inbox.account.teams.find_by(id: @config['target_id'])
      team ? in_inbox(team.members) : []
    else
      Array(@inbox.members.find_by(id: @config['target_id']))
    end
  end

  def reassign
    return if @config['target_type'] == 'user' && @conversation.assignee_id == @config['target_id']

    if @config['target_type'] == 'team'
      @conversation.update!(team_id: @config['target_id'])
    else
      @conversation.update!(assignee_id: @config['target_id'])
    end
    @reassigned = true
  end

  def fixed_owner?
    @fixed_owner = (owner_id = @conversation.contact&.effective_owner_id).present? &&
                   @inbox.inbox_members.exists?(user_id: owner_id)
  end

  def in_inbox(users)
    member_ids = @inbox.members.ids
    inside = users.select { |user| member_ids.include?(user.id) }
    inside.presence || users.to_a
  end

  # previous: a quién le tocaba (no se dice si es la misma persona a quien se escala).
  def meta_for(previous, people)
    previous = nil if @level >= 2 && people.include?(previous)
    { level: @level, minutes: @minutes, contact: @conversation.contact&.name, inbox: @inbox.name,
      previous: previous&.available_name, reassigned: @reassigned, ai: @ai_stalled, fixed_owner: @fixed_owner }
  end

  def notify(user, meta)
    Notification.create!(notification_type: :conversation_escalation, user: user, account: @conversation.account,
                         primary_actor: @conversation, meta: meta)
  end

  def note(meta, people)
    content = Conversations::Escalation::Texts.activity(meta, people.map(&:available_name))
    @conversation.messages.create!(account_id: @conversation.account_id, inbox_id: @conversation.inbox_id,
                                   message_type: :activity, content: content)
  end

  def record(previous)
    ReportingEvent.create!(name: 'conversation_escalated', value: @level, account_id: @conversation.account_id,
                           inbox_id: @conversation.inbox_id, user_id: previous&.id, conversation_id: @conversation.id,
                           event_start_time: @from, event_end_time: Time.current)
  end
end
