# frozen_string_literal: true

# Asistente (Dali) — el Tablero de control (Plan-Informes-BI BI1). Dali NO guarda tableros (eso es del Constructor ›
# Tableros); aquí:
#   bi_ask               un dato suelto con el catálogo de métricas (de base, sin el módulo): el número, su
#                        comparativo, desglose y «cómo se calculó». Nunca SQL: escoge una métrica de bi_search_metrics.
#   bi_search_metrics    qué métricas hay para lo que pregunta
#   bi_list_dashboards   sus tableros guardados con su color (con el módulo)
#   bi_show_dashboard    un tablero generado como tarjeta: semáforo de cada indicador (con el módulo)
#   bi_proposals         lo que propusieron los indicadores en rojo, para aprobarlo (propose_bi_decision)
#   bi_report_gap        lo que pidió y no hay (casos B, C y D): queda en «Lo que pediste y no hay»
#   bi_add_indicator     «agrégalo a mi tablero»: abre el Constructor › Tableros con el pedido (solo el Administrador)
# Se incluye en Assistant::Tools; cada lectura regresa además una tarjeta (Assistant::BiCards).
module Assistant::BiTools
  BI_TOOLS = %w[bi_ask bi_search_metrics bi_list_dashboards bi_show_dashboard bi_proposals bi_report_gap bi_add_indicator].freeze
  BI_PROPOSAL_TOOLS = %w[propose_bi_decision].freeze
  ALERT_COLORS = %w[red yellow].freeze
  ADMIN_NOTE = 'Eso vive en su sistema administrativo (CONTPAQi, Aspel, Microsip…) y Kontrolya todavía no lo trae: anótalo con ' \
               'bi_report_gap caso C y dile que se cubre al conectar su sistema administrativo (o importando un Excel).'

  # Assistant::Tools#call las llama por su nombre (como las de navegación): regresan el resultado y su tarjeta.
  BI_TOOLS.each { |tool| define_method(tool) { |args| bi_tool(tool, args) } }

  def bi_tool(name, args)
    data = public_send("tool_#{name}", args)
    return data if data.key?(:navigate)

    { result: data, card: (Assistant::BiCards.for(name, data, account: @account) unless data[:error]), analysis: true }.compact
  rescue Bi::Query::Denied, Bi::Query::Unknown, ArgumentError => e
    { result: { error: e.message } }
  end

  def tool_bi_search_metrics(args)
    return { metrics: [], note: ADMIN_NOTE } if Bi::Catalog.admin_system?(args['text'])

    found = Bi::Catalog.search(args['text'], bi_ctx, limit: 6)
    { metrics: found.map { |m| m.to_h.slice(:key, :name, :about, :unit, :kind, :dims) },
      note: found.empty? ? 'No hay métrica para eso: usa bi_report_gap (B, C o D) y explícale cómo empezar a tenerlo.' : nil }.compact
  end

  def tool_bi_ask(args)
    metric = Bi::Catalog.find(args['metric']) || Bi::Catalog.search(args['question'], bi_ctx, limit: 1).first
    return { error: 'No encontré esa métrica: busca con bi_search_metrics o anótala con bi_report_gap.' } unless metric

    result = Bi::Query.new(bi_ctx, bi_spec(metric, args)).run(rows: metric.list? || args['who'] == true, top: 10)
    result.merge('rows' => Array(result['rows']).first(10), 'text' => Bi::Format.value(result['value'], metric, result['currency']),
                 'note' => 'Cita el número tal cual y di cómo se calculó en una línea (how). No calcules nada tú.')
  end

  def tool_bi_list_dashboards(_args)
    return { error: I18n.t('bi.errors.module_off') } unless @account.capability?(:control_board)

    boards = BiDashboard.visible_for(account_user)
    { dashboards: boards.map do |b|
                    { id: b.id, name: b.name, indicators: b.bi_indicators.size, colors: b.bi_indicators.filter_map(&:last_color).tally }
                  end,
      note: boards.empty? ? 'No hay tableros: el Administrador los arma en Dali · Constructor › Tableros.' : nil }.compact
  end

  def tool_bi_show_dashboard(args)
    return { error: I18n.t('bi.errors.module_off') } unless @account.capability?(:control_board)

    board = find_board(args)
    return { error: 'No encontré ese tablero (o no lo puedes ver).' } unless board

    layout = Bi::Board::Layout.new(board, bi_ctx, period: args['period'], seller_id: bi_seller_id(args['seller'])).call
    cards = layout[:areas].flat_map { |a| a[:indicators] }
    cards = cards.select { |c| ALERT_COLORS.include?(c[:color]) } if args['only_alerts'] == true
    { dashboard: layout[:board].slice(:id, :name), color: layout[:color], proposals: layout[:proposals],
      indicators: cards.map { |c| bi_card_row(c) } }
  end

  def tool_bi_proposals(_args)
    return { error: I18n.t('bi.errors.module_off') } unless @account.capability?(:control_board)

    ids = BiDashboard.visible_for(account_user).map(&:id)
    list = @account.bi_interventions.proposed.joins(:bi_indicator).where(bi_indicators: { bi_dashboard_id: ids })
                   .includes(bi_indicator: :bi_dashboard).order(created_at: :desc).limit(10)
    { proposals: list.map { |i| Bi::Interventions.as_json(i).slice(:id, :indicator, :title, :diagnosis, :color, :created_at) } }
  end

  def tool_bi_report_gap(args)
    kind = Bi::Catalog.admin_system?("#{args['question']} #{args['missing']}") ? 'C' : args['case']
    request = BiRequest.note!(account: @account, user: @user, question: args['question'].to_s, case_kind: kind,
                              missing: args['missing'], source: 'dali')
    { ok: true, request_id: request.id,
      note: 'Dile que quedó anotado en «Lo que pediste y no hay» (Constructor › Tableros) y cómo empezar a tenerlo.' }
  end

  def tool_bi_add_indicator(args)
    return { result: { error: I18n.t('bi.errors.admin_only') } } unless @grant.admin?

    text = args['request'].to_s.squish.first(500)
    path = "/app/accounts/#{@account.id}/constructor?tab=tableros&pedir=#{ERB::Util.url_encode(text)}"
    { result: { ok: true, opened: 'Constructor › Tableros' }, navigate: path }
  end

  # La tarjeta para confirmar: aprobar o descartar lo que propuso un indicador.
  def prepare_bi_decision(args)
    intervention = @account.bi_interventions.find(args['intervention_id'])
    raise ArgumentError, 'Solo el Administrador o el dueño del tablero decide.' unless Bi::Interventions.can_decide?(intervention, account_user)
    raise ArgumentError, I18n.t('bi.errors.decided') unless intervention.status == 'proposed'

    decision = args['decision'] == 'reject' ? 'reject' : 'approve'
    [{ 'intervention_id' => intervention.id, 'decision' => decision },
     { 'target' => "#{decision == 'reject' ? '✕' : '✓'} #{intervention.bi_indicator.title}: #{intervention.payload['title']}" }]
  end

  private

  def bi_spec(metric, args)
    { 'metric' => metric.key, 'period' => args['period'], 'from' => args['from'], 'to' => args['to'],
      'compare' => args['compare'].presence || 'previous', 'dimension' => (args['dimension'] if metric.dims.include?(args['dimension'])),
      'filters' => { 'seller_id' => bi_seller_id(args['seller']) }.compact }.compact
  end

  def bi_ctx = @bi_ctx ||= Bi::Context.new(account: @account, user: @user, grant: @grant, zone: @zone)

  def account_user = @account_user ||= @account.account_users.find_by(user_id: @user.id)

  def find_board(args)
    boards = BiDashboard.visible_for(account_user)
    return boards.find { |b| b.id == args['dashboard_id'].to_i } if args['dashboard_id'].present?

    words = Bi::Catalog.normalize(args['name'])
    boards.find { |b| Bi::Catalog.normalize(b.name).include?(words) } || (boards.first if words.blank?)
  end

  def bi_seller_id(name)
    return nil if name.blank?

    user = @account.users.where('users.name ILIKE ?', "%#{ActiveRecord::Base.sanitize_sql_like(name.to_s.strip)}%").first
    raise ArgumentError, "No encontré al vendedor «#{name}»." unless user

    user.id
  end

  def bi_card_row(card)
    metric = Bi::Catalog.find(card.dig(:metric, :key))
    result = card[:result].to_h
    { id: card[:id], title: card[:title], color: card[:color], value: result['value'], currency: result['currency'],
      text: metric ? Bi::Format.value(result['value'], metric, result['currency']) : nil,
      reason: card.dig(:evaluation, :reason) || card[:error], doing: card.dig(:doing, :title),
      proposal_id: (card.dig(:doing, :id) if card.dig(:doing, :status) == 'proposed') }.compact
  end
end
