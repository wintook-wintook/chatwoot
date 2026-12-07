// Plan-Roles-Permisos P2 — lo que el rol del usuario deja ver en pantalla. El
// candado de verdad está en el servidor (Access::Grant); esto solo esconde lo
// que de todos modos contestaría «sin permiso».
//
// El perfil trae, por cuenta: { role, areas: { sales: 'own', … }, actions: { … } }.
// Niveles: none (no entra) · own (solo lo suyo) · view (ve todo, no cambia) · all.
import { getCurrentAccount } from './permissionsHelper';

// Entrada del menú principal (key) → área del rol. Inicio no tiene área: siempre se ve.
export const PRIMARY_AREAS = {
  conversations: 'conversations',
  agenda: 'agenda',
  ventas: 'sales',
  servicio: 'service',
  crmzeus: 'sales', // CrmZeus — sin feature flag: lo ve quien tiene Ventas
  contacts: 'clients',
  campaigns: 'campaigns',
  agentes: 'ai_agents',
  reports: 'reports',
  settings: 'settings',
};

// Sin datos de rol (perfil viejo en caché, bot…): no se esconde nada.
const FULL_ACCESS = { role: 'administrator', areas: {}, actions: {} };

export const getUserAccess = (user, accountId) => {
  const account =
    (user && user.accounts && getCurrentAccount(user, accountId)) || {};
  return account.access || FULL_ACCESS;
};

export const areaLevel = (access, area) => {
  if (!area || access.role === 'administrator') return 'all';
  return access.areas[area] || 'all';
};

export const canSeeArea = (access, area) => areaLevel(access, area) !== 'none';

export const seesOnlyOwn = (access, area) => areaLevel(access, area) === 'own';

export const canDo = (access, action) =>
  access.role === 'administrator' || access.actions[action] !== false;

// Servicio › Despacho: asigna a otra persona y ve todo Servicio o Ventas
// (igual que FieldDispatchController#check_dispatcher).
// Presupuesto de ventas (2026-12-03): Administrador y Ventas en «Todo» o «Ver» (Supervisor) ven el de todos en
// Ventas › Presupuesto; los demás (Vendedor, Técnico, Consulta), solo el suyo en Inicio › Mi presupuesto.
export const seesAllBudget = access =>
  ['all', 'view'].includes(areaLevel(access, 'sales'));
export const seesOwnBudget = access => !seesAllBudget(access);

export const canDispatch = access =>
  canDo(access, 'reassign') &&
  ['service', 'sales'].some(area =>
    ['all', 'view'].includes(areaLevel(access, area))
  );

// Pestañas de «de quién» (Mías / No asignadas / Todas) que el rol deja ver en un
// área: con «solo lo suyo» no hay «Todas», y «No asignadas» solo si puede tomarlas.
export const allowedAssigneeTabs = (access, area, tabs) => {
  if (!seesOnlyOwn(access, area)) return tabs;
  return tabs.filter(tab => {
    if (tab === 'all') return false;
    if (tab === 'unassigned') return canDo(access, 'take_unassigned');
    return true;
  });
};

// Área de una ruta según el menú v2: el menú secundario que la contiene y la
// entrada principal de la que cuelga. null = la ruta no es de ningún área.
export const areaForRoute = (route, secondaryMenu) => {
  const menu = secondaryMenu.find(item =>
    item.matches ? item.matches(route) : item.routes.includes(route.name)
  );
  return (menu && PRIMARY_AREAS[menu.parentNav]) || null;
};

// Rol «Distribuidor» (2026-12-03): vende como el vendedor pero más cerrado. Lo que NO abre (su lista blanca está en
// app/services/distributors.rb y en la guía de Dali «distribuidores»): sin Catálogos, embudo, ruta, viáticos,
// cobranza, horas por cobrar, contratos, obligaciones, Mi negocio, Reportes ni Probar agentes.
export const DISTRIBUTOR_BLOCKED = [
  'gestorTickets_business_summary',
  'gestorTickets_task_reports',
  'agent_tester',
  'kanban_dashboard',
  'route_today',
  'travel_expenses',
  'collections',
  'billable_hours',
  'contracts_list',
  'obligations_board',
  'gestorTickets_catalog',
  'product_catalogs',
  'organization_catalogs',
  'sales_conditions',
  'contract_types',
  'follow_up_presets',
  'obligation_types',
  'route_fleet',
  'workshop_equipment_types',
  'unit_inventory',
  'unit_types',
  'surveys_catalog', // Plan-Encuestas
  'appointment_types', // Plan-Agenda-Citas
  'survey_results',
  'canned_list',
];
export const isDistributor = access =>
  !!access && access.role === 'distributor';
export const distributorBlocked = (access, routeName) =>
  isDistributor(access) && DISTRIBUTOR_BLOCKED.includes(routeName);
