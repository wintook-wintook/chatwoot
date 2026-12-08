# frozen_string_literal: true

# Escalamiento por bandeja (2026-12-08) — lo corre Conversations::EscalationJob cada 5 minutos. Una consulta por
# bandeja con escalamiento prendido: las abiertas donde el cliente espera respuesta (Conversation.unattended, que ya
# cuenta la entrega de la IA a una persona) y desde cuándo. Sin IA ni tokens.
#   - El tiempo cuenta en horario laboral si la bandeja lo tiene (WorkingTime).
#   - Si la atiende un agente de IA y no ha contestado en AI_STALL_MINUTES, se avisa ya en el nivel 1 (falló la IA).
#   - Cada nivel avisa una vez por ciclo: el ciclo es «desde cuándo espera» y se guarda en
#     additional_attributes['escalation'] = { from, level, at }. Si le contestan y vuelve a escribir, ciclo nuevo.
class Conversations::Escalation::Runner
  AI_STALL_MINUTES = 5
  PER_INBOX = 500

  def call
    Conversations::Escalation::Settings.enabled_inboxes.find_each do |inbox|
      run_inbox(inbox)
    rescue StandardError => e
      Rails.logger.error("[Escalation] bandeja #{inbox.id}: #{e.class} #{e.message}")
    end
  end

  def run_inbox(inbox)
    config = Conversations::Escalation::Settings.for(inbox)
    waiting(inbox).each { |conversation| check(inbox, config, conversation) }
  end

  private

  def waiting(inbox)
    inbox.conversations.open.unattended.includes(:contact, :assignee, :team)
         .select('conversations.*', "#{Reports::AttentionRules::WAITING_FROM_SQL} AS waiting_from")
         .limit(PER_INBOX)
  end

  def check(inbox, config, conversation)
    from = conversation.waiting_from || conversation.created_at
    return if config['enabled_at'].present? && from < Time.zone.parse(config['enabled_at'])

    minutes = (Conversations::Escalation::WorkingTime.seconds(inbox, from, Time.current) / 60).floor
    done = done_level(conversation, from)
    stalled = ai_stalled?(conversation, from, minutes, config, done)
    level = due_level(config, minutes, stalled)
    return if level <= done

    step = { level: level, minutes: minutes, from: from, ai_stalled: stalled }
    Conversations::Escalation::Actions.new(conversation, inbox: inbox, config: config, step: step).call
    save_state(conversation, from, level)
  end

  def due_level(config, minutes, stalled)
    return 2 if minutes >= config['level2_minutes']
    return 1 if minutes >= config['level1_minutes'] || stalled

    0
  end

  def done_level(conversation, from)
    state = conversation.additional_attributes.to_h['escalation'].to_h
    state['from'] == from.utc.iso8601 ? state['level'].to_i : 0
  end

  # La IA la estaba atendiendo (no la entregó) y no contestó: se avisa antes del nivel 1.
  def ai_stalled?(conversation, from, minutes, config, done)
    return false if done.positive? || minutes < AI_STALL_MINUTES || minutes >= config['level1_minutes']
    return false if handed_off?(conversation, from)

    Conversations::AiAttendant.for(conversation).present?
  end

  def handed_off?(conversation, from)
    at = conversation.additional_attributes.to_h['handoff_at']
    at.present? && Time.zone.parse(at) <= from + 1.second
  end

  def save_state(conversation, from, level)
    state = { 'from' => from.utc.iso8601, 'level' => level, 'at' => Time.current.utc.iso8601 }
    conversation.reload.update_columns(additional_attributes: conversation.additional_attributes.to_h.merge('escalation' => state)) # rubocop:disable Rails/SkipsModelValidations
  end
end
