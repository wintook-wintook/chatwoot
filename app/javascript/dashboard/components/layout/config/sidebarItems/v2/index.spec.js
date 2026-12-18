import { getSidebarItemsV2, primaryMenuV2, caseClassOf } from './index';
import {
  rememberCaseClass,
  rememberCaseView,
} from '../../../../../helper/caseClasses';

const ACCOUNT = 1;
const route = (name, params = {}) => ({ name, params });

// Mismo criterio que Sidebar.vue#activeSecondaryMenu.
const menuFor = r =>
  getSidebarItemsV2(ACCOUNT, r).secondaryMenu.find(menu =>
    menu.matches ? menu.matches(r) : menu.routes.includes(r.name)
  ) || {};

describe('Menú v2', () => {
  beforeEach(() => localStorage.clear());

  it('ordena el menú principal por lo que hace la gente', () => {
    const primary = primaryMenuV2(ACCOUNT, route('home'));
    expect(primary.find(i => i.key === 'servicio').toState).toContain(
      'tickets/support/list'
    );
    expect(primary.map(item => item.key)).toEqual([
      'inicio',
      'conversations',
      'contacts',
      'ventas',
      'servicio',
      'crmzeus',
      'campaigns',
      'agentes',
      'catalogos',
      'reports',
      'settings',
      'hidden_tools',
    ]);
  });

  it('CrmZeus va oculto (se entra con Ctrl+L) y es el único', () => {
    const primary = primaryMenuV2(ACCOUNT, route('home'));
    expect(primary.filter(i => i.hidden).map(i => i.key)).toEqual([
      'crmzeus',
      'hidden_tools',
    ]);
  });

  it('Ventas y Clientes abren la primera opción de su menú', () => {
    rememberCaseView(ACCOUNT, 'commercial', 'list');
    const primary = primaryMenuV2(ACCOUNT, route('home'));
    const ventas = primary.find(i => i.key === 'ventas');
    expect(ventas.toState).toContain('tickets/commercial/list');
    expect(ventas.alternatives[0].toStateName).toBe('kanban_dashboard');
    expect(primary.find(i => i.key === 'contacts').toStateName).toBe(
      'organizations_list'
    );
  });

  it('cada menú secundario tiene su entrada en el principal', () => {
    const keys = primaryMenuV2(ACCOUNT, route('home')).map(item => item.key);
    getSidebarItemsV2(ACCOUNT, route('home')).secondaryMenu.forEach(menu => {
      expect(keys).toContain(menu.parentNav);
    });
  });

  it('las pantallas Comerciales y el embudo de contactos son de Ventas', () => {
    expect(
      menuFor(route('gestorTickets_class_list', { caseClass: 'commercial' }))
        .parentNav
    ).toBe('ventas');
    expect(menuFor(route('kanban_type', { typeId: 3 })).parentNav).toBe(
      'ventas'
    );
    const ventas = menuFor(route('kanban_dashboard'));
    expect(ventas.extraSections).toBeUndefined();
    expect(ventas.menuItems.map(i => i.label)).toEqual([
      'OPPORTUNITIES',
      'CONTACT_FUNNEL',
      'QUOTES',
      'SALES_BUDGET',
      'ROUTE_SALES',
      'UNIT_INVENTORY',
      'COLLECTIONS',
      'TRAVEL_EXPENSES',
      'BILLABLE_HOURS',
    ]);
    // Venta en ruta se abre con sus tres opciones, en el orden del día.
    const routeSales = ventas.menuItems.find(i => i.label === 'ROUTE_SALES');
    expect(routeSales.capability).toBe('route_sales');
    expect(routeSales.children.map(c => c.toStateName)).toEqual([
      'route_today',
      'route_orders',
      'delivery_runs',
    ]);
    // Oportunidades abre el tablero la primera vez y se marca en las tres vistas.
    const opportunities = ventas.menuItems[0];
    expect(opportunities.toState).toContain('tickets/commercial/board');
    expect(opportunities.activeRoutes).toEqual(
      expect.arrayContaining([
        'gestorTickets_class_list',
        'gestorTickets_class_board',
        'gestorTickets_class_metrics',
      ])
    );
  });

  it('las demás clases son de Servicio y sus enlaces siguen la clase actual', () => {
    const r = route('gestorTickets_class_board', { caseClass: 'work_order' });
    const menu = menuFor(r);
    expect(menu.parentNav).toBe('servicio');
    expect(menu.menuItems[0].toState).toContain('tickets/work_order/list');
  });

  it('el detalle de un caso usa la última clase visitada', () => {
    rememberCaseClass(ACCOUNT, 'commercial');
    expect(menuFor(route('gestorTickets_detail', { id: 9 })).parentNav).toBe(
      'ventas'
    );
    rememberCaseClass(ACCOUNT, 'support');
    expect(menuFor(route('gestorTickets_detail', { id: 9 })).parentNav).toBe(
      'servicio'
    );
    expect(caseClassOf(route('home'), ACCOUNT)).toBeNull();
  });

  it('cada área vuelve a la última forma de ver que usó', () => {
    rememberCaseView(ACCOUNT, 'commercial', 'metrics');
    rememberCaseView(ACCOUNT, 'support', 'board');
    const menus = getSidebarItemsV2(ACCOUNT, route('home')).secondaryMenu;
    const item = key => menus.find(m => m.parentNav === key).menuItems;
    expect(item('ventas')[0].toState).toContain('tickets/commercial/metrics');
    expect(item('servicio')).toHaveLength(5);
    expect(item('servicio')[0].toState).toContain('tickets/support/board');
    const primary = primaryMenuV2(ACCOUNT, route('home'));
    expect(primary.find(i => i.key === 'servicio').toState).toContain(
      'tickets/support/board'
    );
  });

  it('Informes: negocio, dashboards por área y conversaciones plegadas', () => {
    const informes = menuFor(route('account_overview_reports'));
    expect(informes.parentNav).toBe('reports');
    expect(informes.menuItems.map(i => i.label)).toEqual([
      'BUSINESS_SUMMARY',
      'CONTROL_BOARDS',
      'SALES_DASHBOARD',
      'SERVICE_DASHBOARD',
      'ROUTE_SALES_REPORT',
      'CASE_RATINGS',
      'PROFITABILITY',
      'CLIENTS_DASHBOARD',
      'CAMPAIGNS_DASHBOARD_REPORT',
      'REPORTS_GROUP_CONVERSATIONS',
    ]);
    expect(menuFor(route('organizations_dashboard')).parentNav).toBe('reports');
    // Plan-Organizador-Sectores F1.5 — Calificaciones solo con la capacidad «Calificar al cerrar».
    expect(informes.menuItems[5].capability).toBe('case_survey');
    // Tablero de control (2026-12-11): segundo, con el módulo.
    expect(informes.menuItems[1].capability).toBe('control_board');
    expect(menuFor(route('control_boards')).parentNav).toBe('reports');
    expect(menuFor(route('conversation_analysis')).parentNav).toBe('reports');
    expect(menuFor(route('case_ratings')).parentNav).toBe('reports');
    expect(informes.menuItems[2].toState).toContain(
      'tickets/commercial/metrics'
    );
    expect(informes.menuItems[3].toState).toContain('tickets/support/metrics');
    const grupo = informes.menuItems[9];
    expect(grupo.collapsible).toBe(true);
    // Análisis de conversaciones: primero del grupo Conversaciones; los mismos que ven Mi negocio.
    expect(grupo.children[0]).toMatchObject({
      toStateName: 'conversation_analysis',
      visibleGetter: 'caseTickets/getCanViewBusinessSummary',
    });
    expect(grupo.children.map(c => c.label)).toEqual([
      'CONVERSATION_ANALYSIS',
      'REPORTS_LIVE',
      'REPORTS_CONVERSATION',
      'REPORTS_BY_AGENT',
      'REPORTS_BY_TEAM',
      'REPORTS_BY_INBOX',
      'REPORTS_BY_LABEL',
      'REPORTS_CSAT_V2',
    ]);
    // Bot ya no sale; Por equipo, Por etiqueta y Satisfacción solo si la cuenta los usa.
    const byState = name => grupo.children.find(c => c.toStateName === name);
    expect(byState('team_reports').visibleGetter).toBe('getUsesTeamReports');
    expect(byState('label_reports').visibleGetter).toBe('getUsesLabelReports');
    expect(byState('csat_reports').visibleGetter).toBe('getUsesCsatReports');
    // El SLA de Chatwoot sale del menú, pero su pantalla sigue en Informes.
    expect(grupo.children.map(c => c.toStateName)).not.toContain('sla_reports');
    expect(menuFor(route('sla_reports')).parentNav).toBe('reports');
    // «Resumen del negocio» sigue también en Inicio › Mi negocio.
    expect(menuFor(route('my_summary')).menuItems.map(i => i.label)).toContain(
      'MY_BUSINESS'
    );
  });

  it('Catálogos: las listas que se usan en todo el sistema', () => {
    const catalogos = menuFor(route('labels_list'));
    expect(catalogos.parentNav).toBe('catalogos');
    // «Productos y servicios» arriba, suelto; luego 4 grupos plegables (Ventas abierto por omisión);
    // cada opción se filtra por permiso/capacidad en Secondary.
    const [productos, predefinidas, ...grupos] = catalogos.menuItems;
    expect(productos.toStateName).toBe('gestorTickets_catalog');
    expect(predefinidas.toStateName).toBe('canned_list');
    expect(grupos.every(g => g.collapsible && g.childrenByAccess)).toBe(true);
    expect(grupos.filter(g => g.defaultOpen).map(g => g.label)).toEqual([
      'CATALOG_GROUP_SALES',
    ]);
    expect(grupos.map(g => [g.label, g.children.map(c => c.label)])).toEqual([
      [
        'CATALOG_GROUP_SALES',
        [
          'ORGANIZATION_CATALOGS',
          'PRODUCT_CATALOGS',
          'SALES_CONDITIONS',
          'CONTRACT_TYPES',
          'ROUTE_FLEET',
          'APPOINTMENT_TYPES',
        ],
      ],
      [
        'CATALOG_GROUP_SERVICE',
        [
          'TICKET_TYPES',
          'CATALOG_CLASSIFICATIONS',
          'CATALOG_SLA_POLICIES',
          'TICKET_CLOSE_REASONS',
          'TICKET_TASK_OUTCOMES',
          'EQUIPMENT_TYPES',
          'OBLIGATION_TYPES',
          'UNIT_TYPES',
        ],
      ],
      [
        'CATALOG_GROUP_COMMUNICATION',
        [
          'WHATSAPP_TEMPLATES',
          'EMAIL_SIGNATURES',
          'FOLLOW_UP_PRESETS',
          'SURVEYS_CATALOG',
        ],
      ],
      ['CATALOG_GROUP_DATA', ['LABELS', 'CUSTOM_ATTRIBUTES']],
    ]);
    const opciones = grupos.flatMap(g => g.children);
    [
      'labels_list',
      'attributes_list',
      'canned_list',
      'whatsapp_templates_index',
      'follow_up_presets',
      'email_signatures',
      'whatsapp_templates_wrapper',
      'whatsapp_templates_new',
      'whatsapp_templates_edit',
      'whatsapp_templates_show',
      'gestorTickets_catalog',
      'sales_conditions',
      'gestorTickets_close_reasons',
      'gestorTickets_types',
      'gestorTickets_type_detail',
      'gestorTickets_classification',
      'gestorTickets_sla',
      'workshop_equipment_types',
      'contract_types',
    ].forEach(name => expect(menuFor(route(name)).parentNav).toBe('catalogos'));
    // Salen de Ajustes y de Casos y etapas.
    const ajustes = menuFor(route('agent_list')).menuItems;
    const labels = ajustes.map(i => i.label);
    [
      'LABELS',
      'CANNED_RESPONSES',
      'WHATSAPP_TEMPLATES',
      'CUSTOM_ATTRIBUTES',
    ].forEach(label => expect(labels).not.toContain(label));
    // Embudos de contactos es configuración: en Ajustes, después de Bandejas.
    const inboxes = ajustes.findIndex(
      i => i.toStateName === 'settings_inbox_list'
    );
    expect(ajustes[inboxes + 1].toStateName).toBe('kanban_types_list');
    expect(menuFor(route('kanban_types_list')).parentNav).toBe('settings');
    const grupo = ajustes.find(i => i.label === 'CASES_AND_STAGES');
    expect(grupo.toStateName).toBe('gestorTickets_rules');
    expect(grupo.children.map(c => c.toStateName)).not.toEqual(
      expect.arrayContaining([
        'gestorTickets_close_reasons',
        'gestorTickets_types',
        'gestorTickets_classification',
        'gestorTickets_sla',
      ])
    );
    // En el menú principal abre el primero; los demás son alternativas (por permiso).
    const primary = primaryMenuV2(ACCOUNT, route('home')).find(
      i => i.key === 'catalogos'
    );
    expect(primary.toStateName).toBe('gestorTickets_catalog');
    expect(primary.alternatives.map(a => a.toStateName)).toEqual([
      'canned_list',
      ...opciones.map(i => i.toStateName),
    ]);
  });

  it('Servicio: casos, recibir equipo (con taller), equipos, agendar rutas y mantenimientos', () => {
    const servicio = menuFor(
      route('gestorTickets_class_list', { caseClass: 'support' })
    );
    expect(servicio.menuItems.map(i => i.toStateName)).toEqual([
      'gestorTickets_class_list',
      'workshop_reception',
      'workshop_equipment',
      'gestorTickets_dispatch',
      'gestorTickets_maintenance',
    ]);
    // Con el módulo basta: si falta activar el taller, lo dice la pantalla (2026-12-17).
    expect(servicio.menuItems[1].capability).toBe('workshop');
    expect(servicio.menuItems[1].visibleGetter).toBeUndefined();
    [
      'gestorTickets_dispatch',
      'workshop_reception',
      'workshop_equipment',
      'gestorTickets_maintenance',
    ].forEach(name => expect(menuFor(route(name)).parentNav).toBe('servicio'));
    // Pagos del cliente va con Obligaciones (pestaña): en Clientes, no en Ventas.
    expect(menuFor(route('client_payments')).parentNav).toBe('contacts');
    // El portal de soporte es configuración: en Ajustes, junto a Casos y etapas.
    expect(menuFor(route('gestorTickets_portals')).parentNav).toBe('settings');
    const ajustes = menuFor(route('agent_list')).menuItems.map(i => i.label);
    expect(ajustes).toContain('SUPPORT_PORTAL');
    // «Configuración de cuenta» vive en Tu empresa (pestañas Datos, Marca y Asistente): ya no sale aparte.
    expect(ajustes).toContain('BUSINESS_PROFILE');
    expect(ajustes).not.toContain('ACCOUNT_SETTINGS');
    expect(menuFor(route('general_settings_index')).parentNav).toBe('settings');
    // El Centro de ayuda está en Agentes IA, junto a Bases de conocimiento; dentro manda su
    // propio menú y se marca Agentes IA en el menú principal.
    const ayuda = menuFor({
      name: 'list_all_locale_articles',
      path: '/app/accounts/1/portals/x/es/articles',
      params: {},
    });
    expect(ayuda.parentNav).toBe('agentes');
    expect(ayuda.menuItems).toEqual([]);
    const agentes = menuFor(route('ready_agents')).menuItems.map(
      i => i.toStateName
    );
    const base = agentes.indexOf('knowledge_sources_list');
    expect(agentes[base + 1]).toBe('default_portal_articles');
    // Y salen de Ajustes › Casos y etapas.
    const grupo = menuFor(route('agent_list')).menuItems.find(
      i => i.label === 'CASES_AND_STAGES'
    );
    expect(grupo.children.map(c => c.toStateName)).not.toContain(
      'gestorTickets_portals'
    );
    expect(grupo.children.map(c => c.toStateName)).toContain(
      'gestorTickets_rules'
    );
  });

  it('Puntaje de tareas dentro de Reglas de uso (y ya no hay Agenda en el menú principal)', () => {
    const primary = primaryMenuV2(ACCOUNT, route('home'));
    expect(primary.map(i => i.key)).not.toContain('agenda');
    // El puntaje de tareas de «Mi día» es una pestaña de Ajustes › Reglas de uso: su pantalla marca Ajustes,
    // pero ya no es una opción suelta del menú.
    expect(menuFor(route('gestorTickets_task_settings')).parentNav).toBe(
      'settings'
    );
    const ajustes = menuFor(route('agent_list')).menuItems;
    expect(ajustes.map(i => i.label)).not.toContain('TASK_SCORING');
    const grupo = ajustes.find(i => i.label === 'CASES_AND_STAGES');
    expect(grupo.children.map(c => c.toStateName)).not.toContain(
      'gestorTickets_task_settings'
    );
  });

  it('Clientes: contactos, organizaciones, contratos y obligaciones', () => {
    const clientes = menuFor(route('contracts_list'));
    expect(clientes.parentNav).toBe('contacts');
    expect(clientes.menuItems.map(i => i.label)).toEqual([
      'ORGANIZATIONS',
      'CONTACTS',
      'CONTRACTS',
      'OBLIGATIONS',
      'SURVEY_RESULTS',
    ]);
    // Plan-Organizador-Sectores F2 — solo con la capacidad (Secondary filtra); con su ícono.
    expect(clientes.menuItems[3]).toMatchObject({
      capability: 'obligations',
      icon: 'document-list-clock',
    });
    ['organizations_list', 'organization_detail', 'obligations_board'].forEach(
      name => expect(menuFor(route(name)).parentNav).toBe('contacts')
    );
  });

  it('Agentes IA y Campañas son dos áreas; lo de IA sale de Ajustes', () => {
    const agentes = menuFor(route('contact_trackings_agents'));
    expect(agentes.parentNav).toBe('agentes');
    expect(agentes.menuItems.map(i => i.label)).toEqual([
      'READY_AGENTS',
      'AI_VOICE',
      'AI_AGENT_LIST',
      'TRACKINGS',
      'KNOWLEDGE_SOURCES',
      'HELP_CENTER.TITLE',
      'CHATGPT',
      'SITE_ANALYSIS',
      'AUTOMATION',
      'MACROS',
    ]);
    [
      'automation_list',
      'macros_wrapper',
      'macros_new',
      'macros_edit',
      'knowledge_sources_list',
      'tracking_templates_list',
    ].forEach(name => expect(menuFor(route(name)).parentNav).toBe('agentes'));
    const campanas = menuFor(route('contact_trackings_campaign_detail'));
    expect(campanas.parentNav).toBe('campaigns');
    expect(campanas.menuItems.map(i => i.label)).toEqual([
      'CAMPAIGNS_AI',
      'CAMPAIGNS_WEB',
      'CAMPAIGNS_SMS',
      'CAMPAIGNS_DASHBOARD',
      'EVENTS',
    ]);
    ['events_list', 'event_detail'].forEach(name =>
      expect(menuFor(route(name)).parentNav).toBe('campaigns')
    );
    expect(menuFor(route('contact_trackings_metrics')).parentNav).toBe(
      'campaigns'
    );
    expect(menuFor(route('captain')).parentNav).toBeUndefined();
    const ajustes = menuFor(route('agent_list')).menuItems.map(i => i.label);
    [
      'AUTOMATION',
      'MACROS',
      'KNOWLEDGE_SOURCES',
      'CHATGPT',
      'TRACKING_TEMPLATES',
      'SITE_ANALYSIS',
    ].forEach(label => expect(ajustes).not.toContain(label));
  });

  it('Servicio nunca enlaza a Comercial', () => {
    rememberCaseClass(ACCOUNT, 'commercial');
    const servicio = getSidebarItemsV2(
      ACCOUNT,
      route('home')
    ).secondaryMenu.find(m => m.parentNav === 'servicio');
    expect(servicio.menuItems[0].toState).toContain('tickets/support/list');
  });

  it('la configuración de casos queda en Ajustes', () => {
    expect(menuFor(route('gestorTickets_rules')).parentNav).toBe('settings');
    const ajustes = menuFor(route('agent_list'));
    expect(ajustes.menuItems.map(i => i.label)).toContain('CASES_AND_STAGES');
  });

  it('Inicio: Mi resumen (con Tareas y Notificaciones como pestañas), Mi negocio, Mi capacitación y Probar agentes', () => {
    const inicio = menuFor(route('my_summary'));
    expect(inicio.menuItems.map(i => i.label)).toEqual([
      'MY_SUMMARY',
      'AGENDA',
      'FIELD_ROUTE',
      'MY_BUSINESS',
      'MY_SALES_BUDGET',
      'TASK_REPORTS',
      'ACADEMY',
      'CRM_BUILDER',
      'AGENT_TESTER',
    ]);
    expect(
      inicio.menuItems.filter(i => i.area === 'agenda').map(i => i.toStateName)
    ).toEqual(['field_route', 'gestorTickets_task_reports']);
    expect(menuFor(route('academy')).parentNav).toBe('inicio');
    // Probar agentes es de Inicio: cualquier usuario entra (ve los agentes «En prueba»).
    expect(menuFor(route('agent_tester')).parentNav).toBe('inicio');
    // Presupuesto de ventas: el de todos en Ventas (Administrador y Supervisor).
    const ventas = menuFor(route('gestorTickets_sales_budgets'));
    expect(ventas.parentNav).toBe('ventas');
    expect(
      ventas.menuItems.find(i => i.label === 'SALES_BUDGET')
    ).toMatchObject({
      toStateName: 'gestorTickets_sales_budgets',
      accessCheck: 'budgetAll',
    });
    // Los que solo ven lo suyo: «Mi presupuesto» en Inicio.
    expect(
      menuFor(route('my_summary')).menuItems.find(
        i => i.label === 'MY_SALES_BUDGET'
      )
    ).toMatchObject({
      toStateName: 'my_sales_budget',
      accessCheck: 'budgetOwn',
    });
    expect(menuFor(route('my_sales_budget')).parentNav).toBe('inicio');
  });

  it('Inicio, Agenda, Agentes IA y Vista de bandeja', () => {
    expect(menuFor(route('notifications_index')).parentNav).toBe('inicio');
    expect(menuFor(route('gestorTickets_business_summary')).parentNav).toBe(
      'inicio'
    );
    // Lo que era Agenda vive en Inicio (2026-12-03).
    ['gestorTickets_task_reports', 'field_route', 'google_calendar'].forEach(
      name => expect(menuFor(route(name)).parentNav).toBe('inicio')
    );
    expect(menuFor(route('inbox_view')).parentNav).toBe('conversations');
  });
});
