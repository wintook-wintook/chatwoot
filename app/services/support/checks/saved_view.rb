# Soporte eficiente · F5 (docs/soporte_eficiente_plan.md): un filtro guardado («Carpetas») de conversaciones, contra lo que la
# persona ve: cuántas trae, cuál condición lo deja vacío o ya no es válida, y cuál deja fuera a una conversación.
#   view = Support::Checks::SavedView.new('Urgentes', account:, user:, grant:)   # suyo o compartido
#   view.findings · view.leaves_out(conversation)
class Support::Checks::SavedView
  # Una condición (o todas) de un filtro guardado, sobre las conversaciones que se le den.
  class Matcher < Conversations::FilterService
    def initialize(conditions, relation, user, account)
      @relation = relation
      payload = conditions.map { |hash| hash.deep_dup.with_indifferent_access }
      payload.last[:query_operator] = nil
      super({ payload: payload }, user, account)
    end

    def base_relation = @relation
    def matching = query_builder(@filters['conversations'])
  end

  delegate :name, to: :@view

  def initialize(name, account:, user:, grant:)
    @account = account
    @user = user
    @grant = grant
    @view = find_view(name)
  end

  def findings
    return [other_view] unless @view.conversation? && conditions.any?

    broken = broken_finding
    return [broken] if broken

    total = matching(conditions, visible).count
    [total.positive? ? works_finding(total) : empty_finding]
  end

  # Con esa conversación: cuál condición la deja fuera.
  def leaves_out(conversation)
    return other_view unless @view.conversation? && conditions.any?

    broken = broken_finding
    return broken if broken

    one = @account.conversations.where(id: conversation.id)
    return finding('view.includes', 'ok', "«#{@view.name}» sí la incluye") if matching(conditions, one).exists?

    out = conditions.reject { |hash| matching([hash], one).exists? }
    finding('view.leaves_out', 'warn', "El filtro «#{@view.name}» la deja fuera",
            detail: "No cumple: #{words_of(out)}.", action: 'Cambia esa condición del filtro, o ese dato de la conversación.')
  end

  private

  def finding(key, status, title, **) = Support::Finding.new(code: "visibility.#{key}", status: status, title: title, **)

  def find_view(name)
    views = CustomFilter.visible_for(@user, account: @account).to_a
    wanted = name.to_s.squish.downcase
    views.find { |view| view.name.downcase == wanted } || views.find { |view| view.name.downcase.include?(wanted) } ||
      raise(ArgumentError, "No encontré el filtro guardado «#{name}» entre los suyos ni los compartidos.")
  end

  def conditions = Array(@view.query.to_h['payload'])
  def words = @words ||= Support::AutomationWords.new(@account)
  def words_of(list) = list.map { |hash| "«#{words.condition(hash)}»" }.join(', ')
  def visible = @grant.conversations(@account.conversations.where(inbox_id: inbox_ids))
  def inbox_ids = @grant.admin? ? @account.inboxes.select(:id) : InboxMember.where(user_id: @user.id).select(:inbox_id)

  def matching(list, relation) = Matcher.new(list, relation, @user, @account).matching

  def works_finding(total)
    finding('view.works', 'ok', "«#{@view.name}» trae #{total} #{total == 1 ? 'conversación' : 'conversaciones'}",
            detail: "Pide: #{words_of(conditions)}.")
  end

  def folder = "Conversaciones › Carpetas › «#{@view.name}»"

  def other_view
    finding('view.not_checked', 'unknown', "«#{@view.name}» no es un filtro de conversaciones: no puedo revisar sus condiciones",
            detail: 'Dime el número de lo que falta y reviso por qué no aparece.')
  end

  def empty_finding
    alone = conditions.reject { |hash| matching([hash], visible).exists? }
    detail = 'Cada condición sola sí trae, pero ninguna conversación cumple todas a la vez.'
    detail = "Ninguna conversación de las que ves cumple: #{words_of(alone)}." if alone.any?
    finding('view.empty', 'warn', "«#{@view.name}» no trae nada",
            detail: "#{detail} Pide: #{words_of(conditions)}.", action: 'Quita o cambia esa condición y guarda el filtro.', where: folder)
  end

  # Una condición que usa algo borrado (un atributo, un operador): la lista da error o sale vacía.
  def broken_finding
    bad = conditions.reject { |hash| runs?(hash) }
    return if bad.empty?

    finding('view.broken', 'fail', "«#{@view.name}» usa algo que ya no existe o no es válido",
            detail: "La condición #{words_of(bad)}.", action: 'Edita el filtro, quita esa condición y guárdalo.', where: folder)
  end

  # La corre sin traer nada: la base igual la revisa (y si truena, no rompe la transacción de quien llama).
  def runs?(hash)
    ActiveRecord::Base.transaction(requires_new: true) { matching([hash], @account.conversations.where('1 = 0')).load }
    true
  rescue CustomExceptions::Base, ActiveRecord::StatementInvalid
    false
  end
end
