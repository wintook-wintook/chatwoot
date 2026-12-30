# Fallas conocidas · K4 (docs/dali_fallas_conocidas_plan.md, D8): una falla que ya se había avisado como corregida, y volvió.
#   Support::FaultReturn.seen?(known, key:, signature:, account_id:)  ¿volvió a salir en esa empresa después de la corrección?
#   Support::FaultReturn.reopen!(ticket, reason)                      reabre su caso con una nota y avisa a su responsable
# Un proceso que sigue con la versión anterior a la corrección puede tronar todavía: eso no es que haya vuelto.
module Support::FaultReturn
  META = Support::SystemFault::META
  SERVER_ERROR = Support::SystemFault::SERVER_ERROR
  ROWS_MAX = 200

  module_function

  # Las colas y la IA se revisan en el momento: si salieron, está pasando ahora.
  def seen?(known, key:, signature:, account_id:)
    errors = SupportInternalError.where(account_id: account_id).where('last_at > ?', known.fixed_at).order(last_at: :desc)
    return seen_on_server?(known, key, account_id, errors) if key.to_s.start_with?(SERVER_ERROR)
    return key.present? if signature.nil?

    errors.where(error_class: signature.split('|').first).limit(ROWS_MAX)
          .any? { |row| Support::FaultSignature.of(row) == signature && !stale?(row, known) }
  end

  # Lo que vio la persona no dice la versión; el error interno de esa pantalla, sí.
  def seen_on_server?(known, key, account_id, errors)
    resource, _, action = key.delete_prefix(SERVER_ERROR).rpartition('.')
    events = SupportErrorEvent.where(account_id: account_id, resource: resource, action: action, status: 500..)
    return false unless events.exists?(['last_at > ?', known.fixed_at])

    rows = errors.where(source: 'screen', place: "#{resource}##{action}").limit(ROWS_MAX).to_a
    rows.empty? || rows.any? { |row| !stale?(row, known) }
  end

  # De una versión que ya corría antes de la corrección y no es con la que se avisó.
  def stale?(row, known)
    version = row.app_version
    return false if version.blank? || version == known.fixed_version

    SupportInternalError.where(app_version: version).exists?(['first_at <= ?', known.fixed_at])
  end

  # Si alguien ya la había reabierto, solo queda la nota.
  def reopen!(ticket, reason)
    Support::Escalation.in_portal_locale do
      ticket.with_lock do
        ticket.add_internal_note!(content: reason)
        next unless Support::KnownFault.new(ticket).fixed_at

        fault = ticket.metadata[META].except('fixed_at', 'fixed_version').merge('returned_at' => Time.current.iso8601)
        ticket.update!(metadata: ticket.metadata.merge(META => fault))
        open_again(ticket, reason)
        tell_owner(ticket, reason)
      end
    end
  end

  def open_again(ticket, reason)
    return ticket.reopen!(reason: reason) if ticket.frozen_for_edit?

    ticket.transition!('in_progress', reason: reason) if CaseTicket::CLOSED_STATUSES.include?(ticket.status)
  end

  # Sin agente, a su equipo.
  def tell_owner(ticket, reason)
    people = ticket.assignee ? [ticket.assignee] : ticket.team&.members.to_a
    people.each do |user|
      NotificationBuilder.new(notification_type: 'support_fault_returned', user: user, account: ticket.account, primary_actor: ticket,
                              secondary_actor: nil, meta: { 'task_title' => reason }).perform
    end
  end
end
