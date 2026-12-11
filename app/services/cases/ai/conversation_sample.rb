# frozen_string_literal: true

# Informes › Análisis de conversaciones — la muestra que lee Dali, la misma para el análisis del equipo, el de una
# persona y el de comparar al equipo: solo conversaciones con clientes (sin el chat interno del equipo), del período y,
# si se pide, de un responsable; con un extracto de sus mensajes (sin notas privadas) y si el cliente ya tiene una
# oportunidad abierta.
module Cases::Ai::ConversationSample
  module_function

  def scope(account, range: nil, user_id: nil)
    scope = account.conversations.where.not(inbox_id: InternalChannel::Access.internal_inbox_ids(account))
    scope = scope.where(last_activity_at: range) if range
    user_id ? scope.where(assignee_id: user_id) : scope
  end

  def take(account, limit:, range: nil, user_id: nil)
    scope(account, range: range, user_id: user_id).order(last_activity_at: :desc).limit(limit).includes(:inbox).to_a
  end

  # «#101 · Whatsapp · oportunidad: no» + sus mensajes «C: …» / «A: …», uno por conversación.
  def lines(account, sample, per:, chars:)
    open = with_opportunity(account, sample)
    texts = excerpts(sample, per, chars)
    sample.map do |convo|
      head = "##{convo.display_id} · #{convo.inbox&.channel_type.to_s.delete_prefix('Channel::')} · " \
             "oportunidad: #{open.include?(convo.contact_id) ? 'sí' : 'no'}"
      ([head] + Array(texts[convo.id])).join("\n")
    end
  end

  def with_opportunity(account, sample)
    account.case_tickets.commercial.where(status: CaseTicket::PENDING_STATUSES, contact_id: sample.filter_map(&:contact_id).uniq)
           .distinct.pluck(:contact_id).to_set
  end

  def excerpts(sample, per, chars)
    rows = Message.where(conversation_id: sample.map(&:id), private: false, message_type: %i[incoming outgoing])
                  .where.not(content: [nil, '']).order(:created_at)
                  .pluck(:conversation_id, :message_type, :content)
    rows.group_by(&:first).transform_values do |list|
      list.first(per).map { |_id, type, content| "#{type.to_s == 'incoming' ? 'C' : 'A'}: #{content.to_s.squish.truncate(chars)}" }
    end
  end

  # El número de conversación como venga: 101, "101", "#101", "conversación 101"; solo si está en la muestra.
  def number(value, ids)
    id = value.to_s[/\d+/].to_i
    ids.include?(id) ? id : nil
  end
end
