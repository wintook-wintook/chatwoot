# Agente de soporte · F18 (docs/agente_soporte_plan.md §10.1), reglas de Oportunidades: «la conversación no entró al
# embudo», «no pasó a la columna». Lo que hace Kanban::FunnelMover, contra ESA conversación, sin mover nada:
#   - entra sola solo la PRIMERA conversación de un contacto nuevo (no de uso interno), por una bandeja del tablero con
#     «Movimiento automático»;
#   - avanza a la PRIMERA columna más adelante con ese disparador; nunca regresa; convertida ya no se mueve; descartada
#     solo sale con un caso nuevo o si el cliente vuelve a escribir.
#   Support::Checks::Rules::Funnel.new(account:, user:, grant:, zone:).call(conversation: 123)
class Support::Checks::Rules::Funnel
  WHERE = 'Oportunidades › Ajustes del embudo'.freeze
  TRIGGERS = { 'conversation_created' => 'llega una conversación nueva', 'first_reply' => 'se le contesta por primera vez',
               'label_added' => 'se le pone la etiqueta %<labels>s', 'appointment_scheduled' => 'se agenda una cita',
               'case_created' => 'se crea un caso', 'conversation_resolved' => 'se resuelve la conversación sin caso' }.freeze

  def initialize(account:, user:, grant:, zone: Time.zone)
    @account = account
    @user = user
    @grant = grant
    @zone = zone
  end

  def call(conversation: nil)
    raise ArgumentError, 'Tu rol no entra a Oportunidades.' unless @grant.allowed?('sales')

    @conversation = @account.conversations.find_by(display_id: conversation.to_s[/\d+/]) ||
                    raise(ArgumentError, 'Dime el número de la conversación (#N).')
    @board = @conversation.kanban_type_process
    Support::Report.new(check: 'module_rules', target: "La conversación ##{@conversation.display_id} en Oportunidades", findings: findings)
  end

  private

  def findings
    return [outside_finding] unless @board

    unless @board.auto_move?
      return [finding('rules.funnel.manual_board', 'warn', "Está en «#{@board.process_name}», que no tiene «Movimiento automático»",
                      detail: 'En ese embudo las tarjetas solo se mueven a mano.', where: WHERE)]
    end

    column = @conversation.kanban_process
    stuck = closed_finding(column)
    return [here(column), stuck] if stuck

    [here(column), *forward_findings(column), behind_finding(column)].compact
  end

  def here(column) = finding('rules.funnel.here', 'ok', "Está en «#{@board.process_name}» › «#{column&.type_process_name || 'sin columna'}»")

  # ---- por qué no entró ----
  def outside_finding
    boards = @account.kanban_type_processes.where(auto_move: true).select { |board| board.entry_inbox?(@conversation.inbox_id) }
    if boards.empty?
      return finding('rules.funnel.no_board', 'warn', "Ningún embudo con «Movimiento automático» toma la bandeja «#{@conversation.inbox&.name}»",
                     where: WHERE, action: 'Agrega esa bandeja a las de entrada del embudo.',
                     fix: { key: 'funnel_entry_inbox', params: { inbox_id: @conversation.inbox_id } })
    end
    return finding('rules.funnel.internal', 'ok', 'Su contacto es de tu empresa (uso interno): no entra a los embudos') if internal?

    finding('rules.funnel.not_new', 'warn', 'No entró porque su contacto ya había escrito antes',
            detail: 'Entra sola solo la primera conversación de un contacto nuevo (un cliente o alguien que ya escribió no es prospecto).',
            action: 'Si sí es oportunidad, agrégala a mano al embudo.')
  end

  def internal? = @account.internal_contact?(@conversation.contact)

  # ---- por qué no avanza ----
  def closed_finding(column)
    if column&.stage_converted?
      finding('rules.funnel.converted', 'ok', 'Ya está convertida: ya no se mueve sola')
    elsif column&.stage_discarded?
      finding('rules.funnel.discarded', 'warn', 'Está descartada: solo sale si se crea su caso o si el cliente vuelve a escribir')
    end
  end

  def forward_findings(_column)
    ahead = Kanban::FunnelMover.new(@conversation).forward_columns(@board).select { |col| Array(col.entry_triggers).any? }
    if ahead.empty?
      return [finding('rules.funnel.no_triggers_ahead', 'warn', 'Ninguna columna más adelante tiene disparador: de aquí solo se mueve a mano',
                      where: WHERE, action: 'Ponle a la columna siguiente un «Entra cuando…».')]
    end

    ahead.first(3).map { |col| ahead_finding(col) }
  end

  def ahead_finding(column)
    when_text = Array(column.entry_triggers).map { |trigger| trigger_text(trigger) }.join(' o ')
    already = already_true(column)
    return finding('rules.funnel.ahead', 'ok', "Pasa a «#{column.type_process_name}» cuando #{when_text}") unless already

    finding('rules.funnel.missed', 'unknown', "Ya #{already}, pero no pasó a «#{column.type_process_name}»",
            detail: 'Pasó antes de que entrara al embudo, con el movimiento automático apagado, o otra columna antes tenía el mismo disparador.',
            action: 'Muévela a mano; lo que pase de aquí en adelante ya la moverá.')
  end

  def trigger_text(trigger)
    labels = Array(trigger['labels']).map { |label| "«#{label}»" }.join(' o ')
    format(TRIGGERS.fetch(trigger['type'].to_s, trigger['type'].to_s), labels: labels)
  end

  # Lo que ya pasó en la conversación y dispararía esa columna.
  def already_true(column) = Array(column.entry_triggers).lazy.filter_map { |trigger| fact_for(trigger) }.first

  def fact_for(trigger)
    case trigger['type']
    when 'label_added'
      hit = (@conversation.label_list & Array(trigger['labels'])).first
      "tiene la etiqueta «#{hit}»" if hit
    when 'first_reply' then 'se le contestó' if @conversation.messages.outgoing.exists?(private: false)
    when 'conversation_resolved' then 'se resolvió' if @conversation.resolved?
    end
  end

  def behind_finding(column)
    behind = @board.kanban_processes.by_position.select { |col| col.position.to_i < column&.position.to_i && Array(col.entry_triggers).any? }
    return if behind.empty?

    finding('rules.funnel.never_back', 'ok', "Nunca la regresa a «#{behind.map(&:type_process_name).join('», «')}» aunque pase su disparador",
            detail: 'Las reglas solo la llevan hacia adelante; mover a mano siempre gana.')
  end

  def finding(code, status, title,
              **opts)
    Support::Finding.new(code: code, status: status, title: title, **opts.slice(:detail, :action, :where, :fix))
  end
end
