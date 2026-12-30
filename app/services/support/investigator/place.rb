# Dali investiga en la plática · I6 (docs/dali_investiga_en_la_platica_plan.md): ¿en qué bandeja pasó lo que cuenta la persona?
# «Los sábados sale cerrado», sin decir cuál, terminó en la primera bandeja que tenía un aviso, y era otra (30/12/2026). Si la causa señala una
# bandeja que la persona no nombró, tiene que citar un mensaje o una conversación de esa bandeja. Lo comprueba el código con lo que sí se leyó.
#   Place.new(investigation).lost?(proofs, result)   señala una bandeja sin haber visto ahí el problema
#   Place.new(investigation).hint                    para el modelo: no dijo en cuál, y tiene estas; nil si la dijo o solo hay una
class Support::Investigator::Place
  SYMPTOMS = { 'messages' => Message, 'conversations' => Conversation }.freeze
  SETTINGS = { 'working_hours' => WorkingHour, 'inbox_members' => InboxMember }.freeze
  CONVERSATION = %r{(?:conversaci[oó]n|chat|conversations/|#)\s*(?:n[uú]mero\s*)?#?(\d+)}i
  INBOXES_MAX = 30

  def initialize(investigation)
    @investigation = investigation
    @account = investigation.account
  end

  def lost?(proofs, result)
    return false if inboxes.one? || proofs.any? { |proof| proof['tabla'] == Support::Investigator::AgentTools::ERRORS }

    blamed = blamed_by(proofs, result)
    blamed.any? && !blamed.intersect?(named + ids(proofs, SYMPTOMS))
  end

  def hint
    return if inboxes.size < 2 || named.any?

    names = visible.first(INBOXES_MAX).map { |inbox| "«#{inbox.name}» (#{inbox.channel_type.demodulize})" }
    "No dijo en cuál bandeja le pasa. Tiene: #{names.join(', ')}." if names.any?
  end

  private

  def inboxes = @inboxes ||= @account.inboxes.where.not(channel_type: 'Channel::Internal').order(:id).to_a

  # A quien no es Administrador no se le nombran las que no ve.
  def visible
    return inboxes unless Support::Investigator::Reach.new(@investigation).own_only?

    inboxes.select { |inbox| inbox.inbox_members.exists?(user_id: @investigation.requested_by_id) }
  end

  # Una revisión de canales no trae el renglón: la bandeja es la que nombra la causa.
  def blamed_by(proofs, result)
    found = proofs.select { |proof| proof['tabla'] == 'inboxes' }.pluck('id') + ids(proofs, SETTINGS)
    return found.uniq if found.any? || proofs.none? { |proof| proof['revision'].to_s.start_with?('channel.') }

    mentioned(result.values_at('causa', 'para_el_cliente').join(' '))
  end

  def ids(proofs, tables)
    proofs.group_by { |proof| proof['tabla'] }.slice(*tables.keys).flat_map do |table, cited|
      tables[table].where(id: cited.pluck('id')).pluck(:inbox_id)
    end & inboxes.map(&:id)
  end

  # Por su nombre o porque dio una conversación de ahí. Solo cuenta lo que escribió la persona, no cómo lo resumió Dali.
  def named = @named ||= mentioned(said) + @account.conversations.where(display_id: numbers).pluck(:inbox_id)
  def numbers = said.scan(CONVERSATION).flatten.first(5).map { |number| number.first(9) }

  def said
    @said ||= Support::Investigator::Brief.said_by(@investigation).presence&.join("\n") || @investigation.reported&.problem.to_s
  end

  def mentioned(text)
    text = plain(text)
    inboxes.select { |inbox| text.match?(/(?<![[:alnum:]])#{Regexp.escape(plain(inbox.name))}(?![[:alnum:]])/) }.map(&:id)
  end

  def plain(text) = I18n.transliterate(text.to_s, locale: :en).downcase.squish
end
