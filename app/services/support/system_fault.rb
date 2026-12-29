# Dali por niveles · F0 (docs/soporte_niveles_ia_plan.md): una falla NUESTRA que salió en una revisión tiene su propio caso,
# aparte de lo que preguntó el cliente. Antes compartían uno: tres problemas distintos cayeron en el mismo caso y sus
# revisiones se dieron por escaladas solo porque a las tres les salió el mismo error nuestro (28/12/2026).
#   fault = Support::SystemFault.new(session)
#   fault.report!     → [CaseTicket] uno por falla. Si ya hay uno abierto de la misma, se le suma a quién le pasa (una nota por persona)
#   fault.outcomes    → [Outcome(ticket, known)] lo mismo, con lo que ya se sabía de cada una: known (Support::KnownFault) nil si es nueva
#   fault.explains?   ¿la falla ES el problema del cliente? Solo entonces la revisión se cierra con ese caso
# Un error interno que calló a su agente (INTERNAL) solo cuenta si ya es una falla conocida: si no, primero se investiga.
# Lo que ya se corrigió y no ha vuelto a salir no abre otro caso (outcome sin ticket).
# El caso guarda en metadata['support_fault'] la falla (key), a quién le pasó (affected) y, si es un error del servidor, su firma
# (signatures, Support::FaultSignature): la misma falla vista desde dos pantallas es un solo caso.
class Support::SystemFault
  # Solo lo nuestro que sí bloquea al usuario. Los correos del sistema (system.mail.*) no afectan sus bandejas: Dali
  # lo menciona y, si quiere, el usuario pide el caso.
  CODES = /\Asystem\.(queue|server_error|ai|assignment\.queue_out_of_sync)/
  SERVER_ERROR = 'system.server_error.'.freeze
  INTERNAL = 'agent_turn.ours.internal_error'.freeze
  META = 'support_fault'.freeze
  TITLE_MAX = 160
  SEEN_MAX = 200
  Outcome = Struct.new(:ticket, :known)

  def self.affected(ticket) = Array(ticket.metadata.to_h.dig(META, 'affected'))
  def self.server_error?(ticket) = ticket.metadata.to_h.dig(META, 'key').to_s.start_with?(SERVER_ERROR)

  def initialize(session)
    @session = session
  end

  delegate :any?, to: :findings

  # Con otra causa a la vista, no. Un error del servidor tampoco basta: puede ser de otra pantalla; cuenta si es el que le
  # salió a esta persona. Las colas o la IA detenidas sí explican que algo no salga.
  def explains?
    return false if current.empty? || other_causes.any?

    current.any? { |finding| !finding['code'].start_with?(SERVER_ERROR) || on_screen?(finding['code']) }
  end

  def report! = outcomes.filter_map(&:ticket)

  def outcomes
    @outcomes ||= portal.with_lock do
      findings.group_by { |finding| identity(finding) }.filter_map { |(key, signature), found| report_one(key, signature, found) }
    end
  end

  private

  def findings = @findings ||= system_findings + internal_findings

  def system_findings
    @session.problem_findings.select { |f| f['status'] == 'fail' && f['code'].match?(CODES) }.uniq { |f| f['code'] }
  end

  def internal_findings
    @session.problem_findings.select { |f| f['status'] == 'fail' && f['code'] == INTERNAL && f['signature'] }
            .uniq { |f| f['signature'] }.select { |f| known(nil, f['signature']) }
  end

  # Las que siguen pasando: lo ya corregido no explica nada, falta que diga si le sigue pasando.
  def current = @current ||= findings.reject { |finding| known(*identity(finding))&.fixed? }

  # [código, firma]: lo que la distingue de otra falla.
  def identity(finding)
    return [nil, finding['signature']] if finding['code'] == INTERNAL

    key = key_of(finding['code'])
    [key, signature_of(key)]
  end

  # Su caso abierto, o el corregido si no ha vuelto a salir desde entonces. Si volvió y su caso sigue abierto, es ese.
  def known(key, signature)
    fault = Support::KnownFault.find(key: key, signature: signature)
    return fault unless fault&.fixed?

    seen = last_seen(key, signature)
    return fault if seen && seen <= fault.fixed_at

    fault.again unless fault.closed?
  end

  # nil: está pasando ahora (las colas, la IA).
  def last_seen(key, signature)
    if key.nil?
      rows = SupportInternalError.where(account_id: @session.account_id, error_class: signature.split('|').first).order(last_at: :desc)
      rows.limit(SEEN_MAX).find { |row| Support::FaultSignature.of(row) == signature }&.last_at
    elsif key.start_with?(SERVER_ERROR)
      resource, _, action = key.delete_prefix(SERVER_ERROR).rpartition('.')
      SupportErrorEvent.where(account_id: @session.account_id, resource: resource, action: action, status: 500..).maximum(:last_at)
    end
  end

  # Las colas se atrasan juntas: una falla. Lo demás, una por código.
  def key_of(code) = code.start_with?('system.queue.') ? 'system.queue' : code

  def other_causes
    causes = @session.causes.reject { |finding| finding['code'].start_with?('system.') || same_screen_error?(finding['code']) }
    return causes if current.none? { |finding| finding['code'] == INTERNAL }

    # Que se quedó callado por ese error está comprobado: las sospechas (warn) no lo ponen en duda.
    causes.select { |finding| finding['status'] == 'fail' && current.exclude?(finding) }
  end

  # screen.contacts.show.server_error es lo mismo que system.server_error.contacts.show, visto desde su pantalla.
  def same_screen_error?(code) = findings.any? { |finding| screen_code(finding['code']) == code }
  def on_screen?(code) = @session.causes.any? { |finding| finding['code'] == screen_code(code) }
  def screen_code(code) = "screen.#{code.delete_prefix(SERVER_ERROR)}.server_error"

  def report_one(key, signature, found)
    fault = known(key, signature)
    return (Outcome.new(create(key, found, signature)) if key) unless fault
    return Outcome.new(nil, fault) if fault.fixed?

    sign(fault.ticket, signature)
    join(fault.ticket) unless joined?(fault.ticket)
    Outcome.new(fault.ticket, fault)
  end

  def joined?(ticket)
    self.class.affected(ticket).any? { |who| who.values_at('account_id', 'user_id') == [@session.account_id, @session.user_id] }
  end

  # El error que tronó en esa pantalla, en esta empresa. Con más de uno distinto no se sabe cuál fue: sin firma.
  def signature_of(key)
    return unless key.start_with?(SERVER_ERROR)

    place = key.delete_prefix(SERVER_ERROR).sub(/\.([^.]+)\z/, '#\1')
    errors = SupportInternalError.where(account_id: @session.account_id, source: 'screen', place: place, level: 'error')
    found = errors.filter_map { |error| Support::FaultSignature.of(error) }.uniq
    found.first if found.one?
  end

  def sign(ticket, signature)
    fault = ticket.metadata[META]
    signed = Support::KnownFault.signed(fault, signature)
    ticket.update!(metadata: ticket.metadata.merge(META => signed)) if signed != fault
  end

  def join(ticket)
    fault = ticket.metadata[META]
    ticket.update!(metadata: ticket.metadata.merge(META => fault.merge('affected' => fault['affected'].to_a + [person])))
    ticket.add_internal_note!(content: t(:also_affects, company: @session.account.name, user: @session.user&.name.to_s))
  end

  def create(key, found, signature)
    ticket = Support::Escalation.create_case(title: "#{t(:fault_prefix)} · #{found.first['title']}".truncate(TITLE_MAX),
                                             description: description(found), ticket_kind: 'incident',
                                             team_id: portal.chat_case['fault_team_id'])
    fault = Support::KnownFault.signed({ 'key' => key, 'affected' => [person] }, signature)
    ticket.update!(metadata: ticket.metadata.to_h.merge(META => fault))
    ticket
  end

  def person = { 'account_id' => @session.account_id, 'user_id' => @session.user_id, 'session_id' => @session.id }

  def description(found)
    lines = found.map { |f| ["- #{f['title']}", f['detail'], "(#{f['code']})"].compact_blank.join(' · ') }
    [t(:automatic), "**#{t(:findings)}**\n#{lines.join("\n")}", "**#{t(:who)}**\n#{Support::Escalation.who(@session)}",
     "**#{t(:asked)}**\n#{@session.problem}", "**#{t(:session)}**\n##{@session.id} · #{@session.source}"].join("\n\n")
  end

  def t(key, **) = I18n.t("support.escalation.#{key}", **)
  def portal = @portal ||= Support::Escalation.portal
end
