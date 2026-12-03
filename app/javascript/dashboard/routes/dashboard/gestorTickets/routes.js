// @tickets_cases
import { frontendURL } from '../../../helper/URLHelper';
import {
  CASE_CLASS_PATTERN,
  CLASS_VIEW_ROUTES,
  lastCaseClass,
} from '../../../helper/caseClasses';

// Plan-Casos E1 (F6) — Lista, Tablero y Métricas existen POR CLASE:
// `tickets/:caseClass/list|board|metrics`. Las rutas de siempre (`tickets`,
// `tickets/kanban`, `tickets/metrics`) quedan como redirección a la última clase
// usada: así no se rompen enlaces guardados, `$router.push({ name: ... })` de las
// vistas ni el menú, que apunta a ellas (neutras).
const toLastClass = view => to => ({
  name: CLASS_VIEW_ROUTES[view],
  params: {
    accountId: to.params.accountId,
    caseClass: lastCaseClass(to.params.accountId),
  },
});
const classProps = route => ({ caseClass: route.params.caseClass });
const AGENT = { permissions: ['administrator', 'agent'] };

export const routes = [
  {
    path: frontendURL('accounts/:accountId/tickets'),
    name: 'gestorTickets_index',
    meta: AGENT,
    redirect: toLastClass('list'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/kanban'),
    name: 'gestorTickets_kanban',
    meta: AGENT,
    redirect: toLastClass('board'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/metrics'),
    name: 'gestorTickets_metrics',
    meta: AGENT,
    redirect: toLastClass('metrics'),
  },
  // Con slug acotado (support|commercial) para no chocar con `tickets/types/:typeId`
  // ni con el catch-all `tickets/:id`.
  {
    path: frontendURL(
      `accounts/:accountId/tickets/:caseClass(${CASE_CLASS_PATTERN})/list`
    ),
    name: CLASS_VIEW_ROUTES.list,
    meta: AGENT,
    component: () => import('../../../views/gestorTickets/Index.vue'),
    props: classProps,
  },
  {
    path: frontendURL(
      `accounts/:accountId/tickets/:caseClass(${CASE_CLASS_PATTERN})/board`
    ),
    name: CLASS_VIEW_ROUTES.board,
    meta: AGENT,
    component: () => import('../../../views/gestorTickets/Kanban.vue'),
    props: classProps,
  },
  {
    path: frontendURL(
      `accounts/:accountId/tickets/:caseClass(${CASE_CLASS_PATTERN})/metrics`
    ),
    name: CLASS_VIEW_ROUTES.metrics,
    meta: AGENT,
    component: () => import('../../../views/gestorTickets/ClassMetrics.vue'),
    props: classProps,
  },
  // Plan-Trabajo-Campo R3 — Servicio › Despacho.
  {
    path: frontendURL('accounts/:accountId/tickets/dispatch'),
    name: 'gestorTickets_dispatch',
    meta: AGENT,
    component: () =>
      import('../../../views/gestorTickets/dispatch/Dispatch.vue'),
  },
  // Plan-Trabajo-Campo R4 — Servicio › Mantenimientos.
  {
    path: frontendURL('accounts/:accountId/tickets/maintenance'),
    name: 'gestorTickets_maintenance',
    meta: AGENT,
    component: () =>
      import('../../../views/gestorTickets/maintenance/MaintenancePlans.vue'),
  },
  // Plan-Servicio-Taller-Equipos — Servicio › Recibir equipo y Catálogos › Tipos de equipo.
  {
    path: frontendURL('accounts/:accountId/tickets/workshop/receive'),
    name: 'workshop_reception',
    meta: AGENT,
    component: () =>
      import('../../../views/gestorTickets/workshop/Reception.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/equipment'),
    name: 'workshop_equipment',
    meta: AGENT,
    component: () =>
      import('../../../views/gestorTickets/workshop/EquipmentList.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/equipment-types'),
    name: 'workshop_equipment_types',
    meta: AGENT,
    component: () =>
      import('../../../views/gestorTickets/workshop/EquipmentTypes.vue'),
  },
  // Plan-Organizador-Sectores F2 — Servicio › Obligaciones y Catálogos › Obligaciones.
  {
    path: frontendURL('accounts/:accountId/tickets/obligations'),
    name: 'obligations_board',
    meta: AGENT,
    component: () => import('../../../views/obligations/ObligationsBoard.vue'),
  },
  // Pagos del cliente (C-PAGO-CLI) va siempre con Obligaciones: es su pestaña. La liga vieja lleva ahí.
  {
    path: frontendURL('accounts/:accountId/tickets/client-payments'),
    name: 'client_payments',
    meta: AGENT,
    redirect: to => ({
      name: 'obligations_board',
      params: to.params,
      query: { tab: 'pagos' },
    }),
  },
  // Catálogos › Condiciones de venta: Condiciones de pago | Condiciones generales (?tab=general).
  {
    path: frontendURL('accounts/:accountId/tickets/sales-conditions'),
    name: 'sales_conditions',
    meta: AGENT,
    component: () =>
      import('../../../views/gestorTickets/catalog/SalesConditions.vue'),
  },
  // Migración CRM Zeus — Catálogos › Catálogos para productos y servicios (categorías, unidades, impuestos,
  // retenciones, listas de precios y monedas; antes eran pestañas de Productos y servicios).
  {
    path: frontendURL('accounts/:accountId/tickets/product-catalogs'),
    name: 'product_catalogs',
    meta: AGENT,
    component: () =>
      import('../../../views/gestorTickets/catalog/ProductCatalogs.vue'),
  },
  // Migración CRM Zeus F3 — Catálogos › Organizaciones (listas, monedas y ubicaciones).
  {
    path: frontendURL('accounts/:accountId/tickets/organization-catalogs'),
    name: 'organization_catalogs',
    meta: AGENT,
    component: () =>
      import('../../../views/organizations/OrganizationCatalogs.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/obligation-types'),
    name: 'obligation_types',
    meta: AGENT,
    component: () => import('../../../views/obligations/ObligationTypes.vue'),
  },
  // Presupuesto de ventas — Ventas › Presupuesto (Administrador y Supervisor: todo, avance y captura).
  {
    path: frontendURL('accounts/:accountId/tickets/budget'),
    name: 'gestorTickets_sales_budgets',
    meta: AGENT,
    component: () =>
      import('../../../views/gestorTickets/salesBudgets/SalesBudgets.vue'),
  },
  // Inicio › Mi presupuesto (Vendedor, Técnico, Consulta): la misma pantalla; el servidor solo da lo suyo.
  {
    path: frontendURL('accounts/:accountId/tickets/my-budget'),
    name: 'my_sales_budget',
    meta: AGENT,
    component: () =>
      import('../../../views/gestorTickets/salesBudgets/SalesBudgets.vue'),
  },
  // Plan-Catalogo-Cotizaciones — Ventas › Cotizaciones (lista, nueva y editor).
  {
    path: frontendURL('accounts/:accountId/tickets/quotes'),
    name: 'gestorTickets_quotes',
    meta: AGENT,
    component: () =>
      import('../../../views/gestorTickets/quotes/QuotesList.vue'),
  },
  // Cotizaciones › Formatos (antes de :id para que no lo tome como cotización).
  {
    path: frontendURL('accounts/:accountId/tickets/quotes/formats'),
    name: 'gestorTickets_quote_formats',
    meta: AGENT,
    component: () =>
      import('../../../views/gestorTickets/quotes/QuoteFormats.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/quotes/new'),
    name: 'gestorTickets_quote_new',
    meta: AGENT,
    component: () =>
      import('../../../views/gestorTickets/quotes/QuoteEditor.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/quotes/:id'),
    name: 'gestorTickets_quote',
    meta: AGENT,
    component: () =>
      import('../../../views/gestorTickets/quotes/QuoteEditor.vue'),
    props: route => ({ quoteId: Number(route.params.id) }),
  },
  // Plan-Catalogo-Cotizaciones — Ventas › Catálogo.
  {
    path: frontendURL('accounts/:accountId/tickets/catalog'),
    name: 'gestorTickets_catalog',
    meta: AGENT,
    component: () => import('../../../views/gestorTickets/catalog/Catalog.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/tasks'),
    name: 'gestorTickets_tasks',
    meta: { permissions: ['administrator', 'agent'] },
    // 2026-12-03: las tareas viven en Inicio › Mi resumen: Mi día es su pestaña; las demás (mine, recurring…) van en
    // la pestaña Tareas con ?view=.
    redirect: to => {
      const { tab, ...query } = to.query;
      const view = tab && tab !== 'my_day' ? tab : null;
      return {
        name: 'my_summary',
        params: to.params,
        query: view
          ? { ...query, tab: 'tasks', view }
          : { ...query, tab: 'my_day' },
      };
    },
  },
  {
    path: frontendURL('accounts/:accountId/tickets/rules'),
    name: 'gestorTickets_rules',
    meta: { permissions: ['administrator'] },
    component: () => import('../../../views/gestorTickets/TicketRules.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/types'),
    name: 'gestorTickets_types',
    meta: { permissions: ['administrator'] },
    component: () => import('../../../views/gestorTickets/TicketTypes.vue'),
  },
  {
    // Detalle de un tipo de caso: tabs de campos personalizados y columnas.
    // 3 segmentos → no choca con el catch-all `tickets/:id` (2 segmentos).
    path: frontendURL('accounts/:accountId/tickets/types/:typeId'),
    name: 'gestorTickets_type_detail',
    meta: { permissions: ['administrator'] },
    component: () =>
      import('../../../views/gestorTickets/TicketTypeDetail.vue'),
    props: route => ({ typeId: Number(route.params.typeId) }),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/classification'),
    name: 'gestorTickets_classification',
    meta: { permissions: ['administrator'] },
    component: () => import('../../../views/gestorTickets/Classification.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/config'),
    name: 'gestorTickets_config',
    meta: { permissions: ['administrator'] },
    component: () => import('../../../views/gestorTickets/FolioConfig.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/sla'),
    name: 'gestorTickets_sla',
    meta: { permissions: ['administrator'] },
    component: () => import('../../../views/gestorTickets/SlaConfig.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/ai'),
    name: 'gestorTickets_ai',
    meta: { permissions: ['administrator'] },
    component: () => import('../../../views/gestorTickets/AiConfig.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/portals'),
    name: 'gestorTickets_portals',
    meta: { permissions: ['administrator'] },
    // Ajustes › Portales: Portal de servicio | Portal del cliente
    component: () => import('../../../views/gestorTickets/PortalsHub.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/commercial-settings'),
    name: 'gestorTickets_commercial_settings',
    meta: { permissions: ['administrator'] },
    component: () =>
      import('../../../views/gestorTickets/CommercialConfig.vue'),
  },
  // Catálogos › Motivos de cierre (salió de la página de arriba).
  {
    path: frontendURL('accounts/:accountId/tickets/close-reasons'),
    name: 'gestorTickets_close_reasons',
    meta: { permissions: ['administrator'] },
    component: () =>
      import('../../../views/gestorTickets/OutcomeReasonsConfig.vue'),
  },
  // Reporte de cierre — Agenda › Reportes y Catálogos › Resultados de tareas.
  {
    path: frontendURL('accounts/:accountId/tickets/task-reports'),
    name: 'gestorTickets_task_reports',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/gestorTickets/TaskReports.vue'),
  },
  {
    // Tareas que se repiten: desde 2026-12-02 es la pestaña «Que se repiten» de
    // Agenda › Tareas; la liga de antes lleva ahí.
    path: frontendURL('accounts/:accountId/tickets/recurring-tasks'),
    name: 'gestorTickets_recurring_tasks',
    meta: { permissions: ['administrator', 'agent'] },
    redirect: to => ({
      name: 'gestorTickets_tasks',
      params: to.params,
      query: { tab: 'recurring' },
    }),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/task-outcomes'),
    name: 'gestorTickets_task_outcomes',
    meta: { permissions: ['administrator'] },
    component: () =>
      import('../../../views/gestorTickets/TaskOutcomesConfig.vue'),
  },
  // Ajustes › Reglas de uso: «Reglas a auditar» y «Puntaje de tareas» (los pesos de
  // «Mi día», Plan-Bandeja-Prioridad F3), en pestañas (?tab=reglas|puntaje).
  {
    path: frontendURL('accounts/:accountId/tickets/task-settings'),
    name: 'gestorTickets_task_settings',
    meta: { permissions: ['administrator'] },
    component: () =>
      import('../../../views/gestorTickets/usageRules/UsageRulesSettings.vue'),
  },
  // «Mi resumen» (Inicio): donde aterriza cada usuario al iniciar sesión, salvo que
  // en su perfil elija otra página (ver routes/index.js → landingRoute).
  {
    path: frontendURL('accounts/:accountId/start'),
    name: 'my_summary',
    meta: AGENT,
    component: () => import('../../../views/gestorTickets/home/MySummary.vue'),
  },
  // Academia Kontrolya — «Mi capacitación»: cada quien su avance (los módulos van por su rol).
  {
    path: frontendURL('accounts/:accountId/academy'),
    name: 'academy',
    meta: AGENT,
    component: () => import('../../../views/academy/AcademyIndex.vue'),
  },
  // «Resumen del negocio»: la ruta es de agente; el backend decide quién lo ve
  // (administradores y autorizados) y el menú lo oculta a los demás.
  {
    path: frontendURL('accounts/:accountId/tickets/summary'),
    name: 'gestorTickets_business_summary',
    meta: AGENT,
    component: () =>
      import('../../../views/gestorTickets/summary/BusinessSummary.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/summary-access'),
    name: 'gestorTickets_business_summary_access',
    meta: { permissions: ['administrator'] },
    component: () =>
      import('../../../views/gestorTickets/summary/BusinessSummaryAccess.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/settings'),
    name: 'gestorTickets_settings',
    meta: { permissions: ['administrator'] },
    component: () => import('../../../views/gestorTickets/Settings.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/tickets/:id'),
    name: 'gestorTickets_detail',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/gestorTickets/TicketDetail.vue'),
    props: route => ({ ticketId: Number(route.params.id) }),
  },
];
