# frozen_string_literal: true

# Asistente (Dali) — conversation_analysis(from, to, sample_size, person, compare, focus): lo mismo que Informes ›
# Análisis de conversaciones (2026-12-07):
#   - del equipo: de qué hablan, quejas, ventas que se escapan y clientes molestos (Cases::Ai::ConversationAnalyst);
#   - de una persona («analiza a Juan», «¿cómo voy vendiendo?»): semáforo por punto, lo que hace bien, lo que debe
#     mejorar y sus ventas que se escapan (Cases::Ai::SellerReview);
#   - comparar al equipo (Cases::Ai::TeamReview).
# attention_report(from, to, person) (2026-12-07): lo mismo que Informes › Por usuario, sin IA — cuánto tardamos en
# contestar, quién tiene clientes esperando, qué tanto se contesta en menos de 5 minutos y lo que contestó la IA
# (Reports::AttentionByUser). Quien ve Mi negocio, a todos; los demás, solo sus números.
# Enfoque Ventas por omisión (o Atención a clientes / Soporte). Permisos de Cases::Ai::ReviewAccess: quien ve Mi
# negocio, cualquiera; los demás, solo sus propias conversaciones. Cuesta tokens: solo cuando lo piden.
module Assistant::AnalysisTools
  include Assistant::WaitingTools
  # waiting_conversations: Assistant::WaitingTools (quién espera respuesta y lo escalado).
  ANALYSIS_READ_TOOLS = %w[conversation_analysis attention_report waiting_conversations].freeze
  ATTENTION_DEFAULT_DAYS = 30
  ANALYSIS_DEFAULT_DAYS = 7

  def tool_conversation_analysis(args)
    mode, person = analysis_target(args)
    return { available: false, hint: "No encontré a «#{args['person']}» en el equipo." } if mode == 'user' && person.nil?

    refusal = Cases::Ai::ReviewAccess.new(@account, @user).refusal(mode, person&.id)
    return { available: false, hint: refusal } if refusal

    range = analysis_range(args)
    result = analysis_run(mode, person, range, args)
    return { available: false, hint: 'No se pudo analizar. Intenta de nuevo en un momento.' } unless result

    { analysis: result, period: "#{range.first.to_date.iso8601} a #{range.last.to_date.iso8601}",
      page: 'Informes › Conversaciones › Análisis de conversaciones', note: ANALYSIS_NOTES[mode] }
  end

  def tool_attention_report(args)
    manager = Cases::Ai::ReviewAccess.new(@account, @user).manager?
    name = args['person'].to_s.strip
    person = name.present? ? analysis_person(name) : nil
    refusal = attention_refusal(name, person, manager)
    return { available: false, hint: refusal } if refusal

    range = analysis_range(args.merge('from' => args['from'].presence || (@zone.today - ATTENTION_DEFAULT_DAYS).iso8601))
    ids = manager ? (person && [person.id]) : [@user.id]
    data = Reports::AttentionByUser.new(@account, range: range, user_ids: ids).call
    attention_answer(data, manager && person.nil?, range)
  end

  ANALYSIS_NOTES = {
    'team' => 'Cuéntalo como informe breve por bloques (de qué hablan, quejas, ventas que se escapan, clientes molestos) ' \
              'citando los #número de conversación; al final, la pantalla para verlo completo.',
    'user' => 'Cuéntalo como retroalimentación a la persona: primero los números (stats), luego cada punto con su color ' \
              '(green=bien, yellow=a veces, red=no lo hace), lo que hace bien, lo que debe mejorar con «lo que pudo decir» ' \
              'y sus ventas que se escapan, citando los #número. Tono de entrenador, sin regaños. first_reply_minutes son ' \
              'minutos: dilo en horas o días, sin el número de minutos.',
    'compare' => 'Cuéntalo como tabla corta por persona (números, puntos en rojo, fortaleza y qué mejorar) y al final lo ' \
                 'que se repite en el equipo.'
  }.freeze

  ATTENTION_NOTE = 'Tiempos típicos (la mitad fue más rápida), desde que escribe el cliente; usa los textos *_text. ' \
                   'unanswered = clientes esperando respuesta ahora. on_time_pct = por ciento contestadas en menos de 5 min. ' \
                   'Lo de la IA va aparte (ai). Ordena por lo que pregunten (más lento, más clientes esperando). Di ' \
                   '«tiempo típico», nunca «promedio». Si people viene vacío, dilo con empty.'

  private

  def attention_refusal(name, person, manager)
    return "No encontré a «#{name}» en el equipo." if name.present? && person.nil?

    'Solo puedes ver tus propios números de atención.' if !manager && person && person != @user
  end

  def attention_answer(data, whole_team, range)
    people = data[:people].map { |row| attention_texts(row) }
    answer = { people: people, period: "#{range.first.to_date.iso8601} a #{range.last.to_date.iso8601}",
               page: 'Informes › Conversaciones › Por usuario', note: ATTENTION_NOTE }
    answer[:empty] = 'En el período no hay conversaciones con clientes ni respuestas medidas.' if people.empty?
    return answer unless whole_team

    answer.merge(team: attention_texts(data[:team]), ai: attention_texts(data[:ai]))
  end

  def attention_texts(row)
    row.merge(%i[first_response reply_time].to_h { |k| [:"#{k}_text", Reports::Typical.text(row[k])] })
       .except(:first_response, :reply_time)
  end

  # compare → todo el equipo comparado; person → esa persona; sin nada → el equipo (quien ve Mi negocio) o él mismo.
  def analysis_target(args)
    return ['compare', nil] if ActiveModel::Type::Boolean.new.cast(args['compare'])

    name = args['person'].to_s.strip
    return ['user', analysis_person(name)] if name.present?

    Cases::Ai::ReviewAccess.new(@account, @user).manager? ? ['team', nil] : ['user', @user]
  end

  def analysis_person(name)
    return @user if %w[yo mi mí mis me].include?(name.downcase)

    users = @account.users.to_a
    exact = users.find { |u| analysis_names(u).include?(name.downcase) }
    return exact if exact

    found = users.select { |u| analysis_names(u).any? { |n| n.include?(name.downcase) } }
    found.first if found.one?
  end

  def analysis_names(user) = [user.name, user.available_name].compact.map { |n| n.to_s.downcase }

  def analysis_run(mode, person, range, args)
    limit = Cases::Ai::ConversationAnalyst.limit(args['sample_size'])
    focus = args['focus']
    case mode
    when 'user' then Cases::Ai::SellerReview.new(account: @account).review(user: person, range: range, limit: limit, focus: focus)
    when 'compare' then Cases::Ai::TeamReview.new(account: @account).review(range: range, limit: limit, focus: focus)
    else Cases::Ai::ConversationAnalyst.new(account: @account).analyze(range: range, limit: limit, focus: focus)
    end
  end

  def analysis_range(args)
    till = @zone.parse(args['to'].to_s)&.end_of_day || @zone.now
    from = @zone.parse(args['from'].to_s)&.beginning_of_day || (till - ANALYSIS_DEFAULT_DAYS.days).beginning_of_day
    from..till
  end
end
