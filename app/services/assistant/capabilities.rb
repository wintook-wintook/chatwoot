# frozen_string_literal: true

# Asistente (Dali) — su alcance PARA ESTE USUARIO, según sus permisos (Access::Grant):
#   · `lines`: lo que puede pedir, para que el modelo conteste «¿en qué me ayudas?»;
#   · `starters`: preguntas de ejemplo para el saludo del panel;
#   · `shortcuts`: los botones fijos del portal de Dali en el teléfono (abren la plática ya encaminada).
# «Aprender a usar la plataforma» (guías de uso) va para todos.
# Ventas solo si tiene el área; con «solo lo suyo», dicho como «tus números».
module Assistant::Capabilities
  module_function

  # account/user: para lo que depende de la cuenta (quién ve Mi negocio). `role`: su rol, para contestar
  # «Como Supervisor te ayudo con…».
  def for(grant, account: nil, user: nil)
    keys = base_keys(grant) + work_keys(grant)
    keys << (grant.own?(:sales) ? 'sales_own' : 'sales') if grant.allowed?(:sales)
    keys.concat(client_keys(grant))
    keys.concat(module_keys(grant, account))
    keys.concat(manager_keys(grant, account, user))
    keys << 'setup' if grant.admin?
    keys << 'guide'
    { lines: keys.map { |k| I18n.t("assistant.capabilities.#{k}") } << I18n.t('assistant.capabilities.limits'),
      starters: starters(grant, account: account, user: user), role: I18n.t("assistant.roles.#{grant.role_key}", default: grant.role_key.to_s) }
  end

  # Lo de quien dirige (Assistant::ManagerTools): Mi negocio y el análisis de conversaciones, el equipo, la cobranza
  # y los contratos, cada uno con el mismo permiso que su pantalla.
  def manager_keys(grant, account, user)
    business = account && user && CaseSetting.for_account(account).business_summary_visible_to?(user)
    # El análisis se ofrece aunque su IA esté apagada: al pedirlo, Dali dice dónde prenderla (AnalysisTools).
    # Quien no ve Mi negocio puede pedir el análisis de sus propias conversaciones (Cases::Ai::ReviewAccess).
    { 'business' => business, 'analysis' => business, 'my_analysis' => user.present? && !business,
      'team' => team_view?(grant), 'collections' => grant.admin?, 'contracts' => contracts_view?(grant) }.select { |_k, v| v }.keys
  end

  # Venta en ruta y Tablero de control.
  def module_keys(grant, account) = route_keys(grant, account) + bi_keys(grant, account)

  # Tablero de control (2026-12-11): preguntar cualquier cifra con el catálogo de métricas es de base (si ve alguna); sus
  # tableros guardados y semáforos, con el módulo.
  def bi_keys(grant, account)
    return [] unless account

    keys = []
    keys << 'bi' if Bi::Catalog.available(Bi::Context.new(account: account, user: nil, grant: grant)).any?
    keys << 'control_board' if account.capability?(:control_board)
    keys
  end

  # Cotizar (Ventas con escritura) y el expediente del cliente (2026-12-10: buscar y mandar sus archivos, con Clientes o casos).
  def client_keys(grant)
    { 'quotes' => grant.writable?(:sales), 'files' => grant.allowed?(:clients) || grant.case_area_allowed? }.select { |_k, v| v }.keys
  end

  # Venta en ruta: «Ruta de hoy» y levantar pedidos, para quien ve Ventas (no el Distribuidor) y con la capacidad prendida.
  def route_keys(grant, account)
    account&.capability?(:route_sales) && grant.allowed?(:sales) && !grant.distributor? ? %w[route_sales] : []
  end

  # «Qué tienes hoy» y anotar/agendar: solo con la Agenda, con Clientes o con casos (2026-12-04: no al rol Consulta).
  def base_keys(grant)
    keys = []
    keys << 'consult' if grant.allowed?(:agenda) || grant.case_area_allowed?
    keys << 'record' if grant.writable?(:agenda) || grant.case_area_allowed? || grant.writable?(:clients)
    keys
  end

  # Ve la Agenda de todos (igual que «Día de:»).
  def team_view?(grant) = grant.admin? || (grant.allowed?(:agenda) && !grant.own?(:agenda))

  # El Distribuidor no tiene Contratos (en su pantalla está escondido).
  def contracts_view?(grant) = grant.admin? || (!grant.distributor? && (grant.allowed?(:clients) || grant.allowed?(:sales)))

  # Casos, contestar, delegar y campo, según el rol.
  def work_keys(grant)
    keys = []
    keys << 'cases' if grant.case_area_allowed?
    keys << 'reply' if grant.writable?(:conversations)
    keys << 'delegate' if grant.allowed?(:conversations)
    keys.concat(agenda_keys(grant))
    keys << 'client_tasks' if grant.case_area_allowed?
    keys << 'nfc' if grant.allowed?(:campaigns)
    keys
  end

  # Campo y, si ve la Agenda de todos, el día de las personas del equipo.
  def agenda_keys(grant)
    return [] unless grant.allowed?(:agenda)

    grant.own?(:agenda) ? %w[field] : %w[field team_day]
  end

  # Las preguntas de ejemplo del saludo (plática nueva con «+»): quien dirige ve primero lo que necesita atención.
  def starters(grant, account: nil, user: nil)
    list = []
    list << I18n.t('assistant.starters.today') if grant.allowed?(:agenda) || grant.case_area_allowed?
    manager = manager_keys(grant, account, user)
    list << I18n.t('assistant.starters.attention') if manager.include?('business')
    list << I18n.t('assistant.starters.analysis') if manager.include?('analysis')
    list << I18n.t('assistant.starters.sales_month') << I18n.t('assistant.starters.closing') if grant.allowed?(:sales)
    list << I18n.t('assistant.starters.how_to') if grant.allowed?(:agenda)
    list << I18n.t('assistant.starters.help')
    list
  end

  # Los de trabajo diario: contestar, cotizar, ruta del día, agendar, anotar y ventas, según lo que puede escribir.
  def work_shortcuts(grant)
    { 'reply' => grant.writable?(:conversations), 'quote' => grant.writable?(:sales), 'route' => grant.allowed?(:agenda),
      'meeting' => grant.writable?(:agenda) || grant.case_area_allowed?,
      'note' => grant.writable?(:clients) || grant.case_area_allowed?, 'sales' => grant.allowed?(:sales) }.select { |_k, v| v }.keys
  end

  # Los botones rápidos de la app (arriba de donde se escribe): los de quien dirige van después de «Mi día».
  def shortcuts(grant, account: nil, user: nil)
    keys = (base_keys(grant).include?('consult') ? %w[today] : []) +
           route_keys(grant, account) + manager_keys(grant, account, user) + work_shortcuts(grant)
    keys.map { |k| { key: k, label: I18n.t("assistant.shortcuts.#{k}.label"), prompt: I18n.t("assistant.shortcuts.#{k}.prompt") } }
  end
end
