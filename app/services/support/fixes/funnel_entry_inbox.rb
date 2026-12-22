# B2 (docs/agente_soporte_plan.md §10.2, F22): ningún embudo con «Movimiento automático» toma la bandeja de una
# conversación (F18). La persona elige a qué embudo agregarla como bandeja de entrada. Solo el Administrador
# (el que edita embudos en su pantalla, KanbanTypeProcessPolicy#update?); se puede deshacer. Desde ahí entran
# solas las conversaciones nuevas (la de ahora no se mueve).
class Support::Fixes::FunnelEntryInbox < Support::Fixes::Base
  def allowed? = grant.admin? && inbox.present?
  def needed? = boards.none? { |board| board.entry_inbox?(inbox.id) }
  def reversible? = true
  def question = '¿A qué embudo entra?'
  def done = "Listo: las conversaciones nuevas de «#{inbox.name}» entran a «#{chosen&.process_name}»."
  def options = boards.map { |board| [board.id, board.process_name] }

  def preview
    { what: "Agregar la bandeja «#{inbox.name}» a la entrada de un embudo",
      change: 'Sus conversaciones nuevas entran solas al embudo (la de ahora no se mueve)', reversible: true }
  end

  def apply!
    before = Array(chosen.entry_inbox_ids)
    chosen.update!(entry_inbox_ids: (before.map(&:to_i) + [inbox.id]).uniq)
    { before: { 'board_id' => chosen.id, 'entry_inbox_ids' => before },
      after: { 'board_id' => chosen.id, 'entry_inbox_ids' => chosen.reload.entry_inbox_ids } }
  end

  # Solo quita la bandeja que agregó el arreglo; lo que se cambió después en el embudo se respeta.
  def undo!(before:, **)
    board = account.kanban_type_processes.find_by(id: before['board_id'])
    return unless board && before['entry_inbox_ids'].map(&:to_i).exclude?(inbox.id)

    board.update!(entry_inbox_ids: Array(board.entry_inbox_ids).map(&:to_i) - [inbox.id])
  end

  private

  def inbox = @inbox ||= account.inboxes.find_by(id: params['inbox_id'])
  def boards = account.kanban_type_processes.where(auto_move: true).order(:id).to_a
  def chosen = choice && account.kanban_type_processes.where(auto_move: true).find_by(id: choice)
end
