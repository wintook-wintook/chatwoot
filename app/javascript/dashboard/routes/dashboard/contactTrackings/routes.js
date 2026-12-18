// proyecto@contact_tracking — Dashboard de Seguimientos
import { frontendURL } from '../../../helper/URLHelper';
import {
  ROLES,
  CONVERSATION_PERMISSIONS,
} from 'dashboard/constants/permissions.js';

// feat/agentes_ia_unificado: la lista y el espacio del agente reciben a quien antes
// entraba por Ajustes › Agentes IA (también roles personalizados).
const AGENTS_PERMISSIONS = [...ROLES, ...CONVERSATION_PERMISSIONS];

export const routes = [
  {
    path: frontendURL('accounts/:accountId/tracking-dashboard'),
    name: 'contact_trackings_dashboard',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/contactTrackings/Dashboard.vue'),
  },
  {
    // Agentes listos: puestos empaquetados que la empresa activa en sus bandejas.
    path: frontendURL('accounts/:accountId/tracking-dashboard/ready-agents'),
    name: 'ready_agents',
    meta: { permissions: ['administrator'] },
    component: () => import('../../../views/readyAgents/Index.vue'),
  },
  {
    // «Cómo habla tu empresa»: base común de Seguimiento IA y Agentes listos.
    path: frontendURL('accounts/:accountId/tracking-dashboard/company-voice'),
    name: 'ai_voice',
    meta: { permissions: ['administrator'] },
    component: () => import('../../../views/readyAgents/CompanyVoice.vue'),
  },
  {
    // Catálogos › Plantillas de seguimiento (las recetas del Seguimiento IA).
    path: frontendURL(
      'accounts/:accountId/tracking-dashboard/follow-up-templates'
    ),
    name: 'follow_up_presets',
    meta: { permissions: ['administrator'] },
    component: () =>
      import('../../../views/readyAgents/FollowUpPresetsPage.vue'),
  },
  {
    // Catálogos › Firmas de correo (para las campañas por correo).
    path: frontendURL('accounts/:accountId/email-signatures'),
    name: 'email_signatures',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/emailSignatures/Index.vue'),
  },
  {
    // proyecto@contact_tracking — Agentes IA dentro del dashboard (reutiliza la vista de Settings)
    path: frontendURL('accounts/:accountId/tracking-dashboard/agents'),
    name: 'contact_trackings_agents',
    meta: { permissions: AGENTS_PERMISSIONS },
    component: () => import('../settings/trackingTemplates/Index.vue'),
  },
  {
    // feat/agentes_ia_unificado — el espacio de un agente: Entrenamiento (el
    // Asistente), Ficha y Versiones. :templateId es un número o «new».
    path: frontendURL(
      'accounts/:accountId/tracking-dashboard/agents/:templateId(\\d+|new)'
    ),
    name: 'contact_trackings_agent',
    meta: { permissions: AGENTS_PERMISSIONS },
    component: () =>
      import('../../../views/contactTrackings/AgentWorkspace.vue'),
  },
  {
    // Probador de agentes (Plan-Motor-Agentes.md §11.13): fuera del diseño de los agentes, para
    // probar uno 1.0 o 2.0 como cliente, con lotes y bitácora.
    path: frontendURL('accounts/:accountId/tracking-dashboard/tester'),
    name: 'agent_tester',
    meta: { permissions: AGENTS_PERMISSIONS }, // en Inicio: cualquier usuario
    component: () => import('../../../views/agentTester/AgentTester.vue'),
  },
  {
    // Motor 2.0 (Plan-Motor-Agentes.md §11.11): la ficha de un agente 2.0. Misma lista y
    // tablas que Agentes a medida; la ficha 1.0 sigue en contact_trackings_agent.
    path: frontendURL(
      'accounts/:accountId/tracking-dashboard/agents2/:templateId(\\d+|new)'
    ),
    name: 'motor2_agent',
    meta: { permissions: ['administrator'] },
    component: () => import('../../../views/motor2/AgentPage.vue'),
  },
  {
    // proyecto@asistente_agentes_ia — el Asistente ya no es una pantalla aparte: vive
    // dentro del espacio del agente. Los enlaces viejos (?template_id=N, ?nuevo=1)
    // llegan al mismo lugar.
    path: frontendURL('accounts/:accountId/tracking-dashboard/assistant'),
    name: 'contact_trackings_assistant',
    meta: { permissions: ['administrator'] },
    redirect: to => ({
      name: 'contact_trackings_agent',
      params: {
        accountId: to.params.accountId,
        templateId: to.query.template_id ? String(to.query.template_id) : 'new',
      },
      query: { seccion: 'training' },
    }),
  },
  {
    path: frontendURL('accounts/:accountId/tracking-dashboard/metrics'),
    name: 'contact_trackings_metrics',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/contactTrackings/Dashboard.vue'),
  },
  {
    // @campanas_vendedor — listado de campañas (corridas de asignación masiva)
    path: frontendURL('accounts/:accountId/tracking-dashboard/campaigns'),
    name: 'contact_trackings_campaigns',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/contactTrackings/Campaigns.vue'),
  },
  {
    // @campanas_vendedor — detalle de una campaña (cola de prospectos + KPIs)
    path: frontendURL(
      'accounts/:accountId/tracking-dashboard/campaigns/:campaignId'
    ),
    name: 'contact_trackings_campaign_detail',
    meta: { permissions: ['administrator', 'agent'] },
    component: () =>
      import('../../../views/contactTrackings/CampaignDetail.vue'),
  },
  // Cobranza: la cartera por cortes y su agente (solo administradores)
  {
    path: frontendURL('accounts/:accountId/collections'),
    name: 'collections',
    meta: { permissions: ['administrator'] },
    component: () => import('../../../views/collections/Index.vue'),
  },
  // Ventas › Horas por cobrar (Plan-Organizador-Sectores F1.3; el servidor pide Ventas o Administrador)
  {
    path: frontendURL('accounts/:accountId/billable-hours'),
    name: 'billable_hours',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/billableHours/BillableHours.vue'),
  },
  // Informes › Calificaciones (Plan-Organizador-Sectores F1.5; el servidor pide Informes, Servicio o Administrador)
  {
    path: frontendURL('accounts/:accountId/case-ratings'),
    name: 'case_ratings',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/caseRatings/CaseRatings.vue'),
  },
  // Venta en ruta y reparto (capacidad route_sales; el servidor decide quién ve y hace qué)
  {
    path: frontendURL('accounts/:accountId/route-sales/fleet'),
    name: 'route_fleet',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/routeSales/Fleet.vue'),
  },
  // Rutas vive como pestaña de «Rutas y flotilla»; la liga de antes lleva ahí
  {
    path: frontendURL('accounts/:accountId/route-sales/routes'),
    name: 'sales_routes',
    meta: { permissions: ['administrator', 'agent'] },
    redirect: to => ({
      name: 'route_fleet',
      params: to.params,
      query: { tab: 'routes' },
    }),
  },
  {
    path: frontendURL('accounts/:accountId/route-day'),
    name: 'route_today',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/routeSales/RouteToday.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/route-orders'),
    name: 'route_orders',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/routeSales/RouteOrders.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/delivery-runs'),
    name: 'delivery_runs',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/routeSales/DeliveryRuns.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/route-sales-report'),
    name: 'route_sales_report',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/routeSales/RouteSalesReport.vue'),
  },
  // Ventas › Control de viáticos (capacidad travel_expenses; el servidor decide quién registra, aprueba y ve)
  {
    path: frontendURL('accounts/:accountId/travel-expenses'),
    name: 'travel_expenses',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/travelExpenses/TravelExpenses.vue'),
  },
  // Plan-Constructor-CRM — «Construye tu Kontrolya con Dali» (solo el Administrador)
  {
    path: frontendURL('accounts/:accountId/constructor'),
    name: 'crm_builder',
    meta: { permissions: ['administrator'] },
    component: () => import('../../../views/crmBuilder/CrmBuilder.vue'),
  },
  // Plan-Venta-Unidades U1 — Ventas › Inventario de unidades y Catálogos › Tipos de unidad (capacidad unit_inventory)
  {
    path: frontendURL('accounts/:accountId/unit-inventory'),
    name: 'unit_inventory',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/unitSales/UnitInventory.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/unit-types'),
    name: 'unit_types',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/unitSales/UnitTypes.vue'),
  },
  // Plan-Agenda-Citas — Catálogos › Tipos de cita (base; horarios, recursos y reportes del módulo Agenda avanzada)
  {
    path: frontendURL('accounts/:accountId/appointment-types'),
    name: 'appointment_types',
    meta: { permissions: ['administrator', 'agent'] },
    component: () =>
      import('../../../views/appointmentTypes/AppointmentTypes.vue'),
  },
  // Plan-Encuestas — Catálogos › Encuestas y Clientes › Opinión de clientes (módulo surveys)
  {
    path: frontendURL('accounts/:accountId/surveys'),
    name: 'surveys_catalog',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/surveys/SurveyCatalog.vue'),
  },
  {
    path: frontendURL('accounts/:accountId/survey-results'),
    name: 'survey_results',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/surveys/SurveyResults.vue'),
  },
  // «Esta parte está apagada» (Plan-Organizador-Sectores §8): liga a una capacidad apagada (helper/routeCapabilities).
  {
    path: frontendURL('accounts/:accountId/apagado'),
    name: 'capability_off',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/capabilityOff/CapabilityOff.vue'),
  },
  // Informes › Análisis de conversaciones (el servidor pide lo mismo que Mi negocio: administrador, Supervisor,
  // Consulta o autorizados)
  {
    path: frontendURL('accounts/:accountId/conversation-analysis'),
    name: 'conversation_analysis',
    meta: { permissions: ['administrator', 'agent'] },
    component: () =>
      import('../../../views/conversationAnalysis/ConversationAnalysis.vue'),
  },
  // Informes › Rentabilidad (Plan-Organizador-Sectores F2 · C-RENTAB; el servidor pide Informes o Administrador)
  {
    path: frontendURL('accounts/:accountId/profitability'),
    name: 'profitability',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/profitability/Profitability.vue'),
  },
  // Informes › Tableros de control (Plan-Informes-BI, 2026-12-11; el servidor pide el módulo y arma los números con
  // los permisos de cada quien)
  {
    path: frontendURL('accounts/:accountId/control-boards'),
    name: 'control_boards',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/controlBoard/ControlBoards.vue'),
  },
  // Campaña con Vendedor IA (Motor 2.0): pantalla nueva (la 1.0 de arriba no cambia)
  {
    path: frontendURL('accounts/:accountId/tracking-dashboard/campaigns2/new'),
    name: 'campaigns2_new',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/campaigns2/CampaignWizard.vue'),
  },
  {
    path: frontendURL(
      'accounts/:accountId/tracking-dashboard/campaigns2/:campaignId/edit'
    ),
    name: 'campaigns2_edit',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/campaigns2/CampaignWizard.vue'),
  },
  {
    path: frontendURL(
      'accounts/:accountId/tracking-dashboard/campaigns2/:campaignId'
    ),
    name: 'campaigns2_detail',
    meta: { permissions: ['administrator', 'agent'] },
    component: () => import('../../../views/campaigns2/CampaignResults.vue'),
  },
];
