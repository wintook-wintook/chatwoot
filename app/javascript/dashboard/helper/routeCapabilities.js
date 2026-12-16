// Plan-Organizador-Sectores §8 — las pantallas de cada capacidad del sector. Con la capacidad apagada (Ajustes ›
// Tu empresa › Capacidades), entrar por una liga lleva a «Esta parte está apagada» en vez de abrirla. El menú ya las
// esconde (`capability:` en sidebarItems/v2) y el servidor las rechaza (RequiresCapability).
export const ROUTE_CAPABILITIES = {
  gestorTickets_dispatch: 'field',
  // field_route («Mis visitas») no: es de todos los que tienen Agenda (sin la capacidad, solo las visitas de la agenda).
  field_visit: 'field',
  gestorTickets_maintenance: 'maintenance',
  workshop_reception: 'workshop',
  workshop_equipment: 'equipment',
  workshop_equipment_types: 'equipment',
  obligations_board: 'obligations',
  obligation_types: 'obligations',
  billable_hours: 'billable_hours',
  travel_expenses: 'travel_expenses',
  route_fleet: 'route_sales',
  sales_routes: 'route_sales',
  route_today: 'route_sales',
  route_orders: 'route_sales',
  delivery_runs: 'route_sales',
  route_sales_report: 'route_sales',
  unit_inventory: 'unit_inventory',
  unit_types: 'unit_inventory',
  surveys_catalog: 'surveys', // Plan-Encuestas
  survey_results: 'surveys',
  // Módulo «Agentes de IA» (2026-12-15): el menú sigue visible; sin el módulo, cada pantalla de agentes avisa.
  // Las campañas, Dali, las bases de conocimiento y el Centro de ayuda no se cierran.
  ready_agents: 'ai_agents',
  ai_voice: 'ai_agents',
  contact_trackings_agents: 'ai_agents',
  contact_trackings_agent: 'ai_agents',
  motor2_agent: 'ai_agents',
  contact_trackings_assistant: 'ai_agents',
  contact_trackings_dashboard: 'ai_agents',
  agent_tester: 'ai_agents',
};

// 2026-12-15: al abrir una liga en frío la cuenta todavía no está cargada (sin `capabilities`, todo pasaba): si la
// pantalla es de una capacidad, primero hay que traer la cuenta.
export const needsAccount = (to, getAccount) => {
  const accountId = Number(to.params && to.params.accountId);
  if (!ROUTE_CAPABILITIES[to.name] || !accountId) return false;
  const account = getAccount(accountId) || {};
  return !Array.isArray(account.capabilities);
};

// La ruta a la que hay que mandar si la capacidad de `to` está apagada (o null).
export const capabilityOffRoute = (to, hasCapability) => {
  const capability = ROUTE_CAPABILITIES[to.name];
  const accountId = Number(to.params && to.params.accountId);
  if (!capability || !accountId || hasCapability(accountId, capability))
    return null;
  return {
    name: 'capability_off',
    params: { accountId },
    query: { capability },
  };
};
