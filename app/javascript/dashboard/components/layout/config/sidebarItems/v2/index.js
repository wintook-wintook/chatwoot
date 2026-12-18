// Menú v2 — reacomodo por lo que hace la gente (Inicio, Conversaciones, Ventas,
// Servicio, Agenda, Clientes, Agentes IA, Informes, Catálogos, Ajustes). Ver
// docs/vault-tickets/implementacion/Plan-Reacomodo-Menu.md.
//
// No reemplaza los archivos del menú de antes: los reusa y los reparte. Se
// enciende con MENU_V2 en ../../default-sidebar.js; apagado, vuelve el menú
// anterior tal cual. Ninguna ruta cambia.
//
// Ventas y Servicio comparten las pantallas de casos (`tickets/:caseClass/...`):
// el menú se elige con `matches(route)` por la clase de la ruta (Comercial →
// Ventas, las demás → Servicio). El detalle de un caso no trae la clase en la
// ruta: usa la última clase visitada.
import { FEATURE_FLAGS } from '../../../../../featureFlags';
import { frontendURL } from '../../../../../helper/URLHelper';
import {
  CLASS_VIEW_ROUTES,
  DEFAULT_CASE_CLASS,
  lastCaseClass,
  lastCaseView,
} from '../../../../../helper/caseClasses';
import conversations from '../conversations';
import contacts from '../contacts';
import reports from '../reports';
import campaigns from '../campaigns';
import settings from '../settings';
import gestorTickets from '../gestorTickets';

const COMMERCIAL = 'commercial';
const CLASS_ROUTES = Object.values(CLASS_VIEW_ROUTES);
const KANBAN_ROUTES = [
  'kanban_dashboard',
  'kanban_board',
  'kanban_processes',
  'kanban_label',
  'label_kanban',
  'kanban_through_label',
  'kanban_status',
  'kanban_through_status',
  'kanban_type',
];
const CASE_SETTINGS_ROUTES = [
  'gestorTickets_rules',
  'gestorTickets_types',
  'gestorTickets_type_detail',
  'gestorTickets_classification',
  'gestorTickets_sla',
  'gestorTickets_ai',
  'gestorTickets_portals',
  'gestorTickets_settings',
  'gestorTickets_commercial_settings',
  'gestorTickets_close_reasons',
  'gestorTickets_task_outcomes',
  'gestorTickets_task_settings',
  'gestorTickets_config',
  'gestorTickets_business_summary_access',
];

// Catálogos: las listas que se dan de alta una vez y se usan en todo el sistema
// para clasificar o llenar datos. Salen de Ajustes y de las áreas (las mismas
// pantallas y direcciones; solo cambia el menú).
const CATALOG_SETTINGS = [
  'labels_list',
  'attributes_list',
  'canned_list',
  'whatsapp_templates_index',
];
const CATALOG_SETTINGS_ROUTES = [
  ...CATALOG_SETTINGS,
  'whatsapp_templates_wrapper',
  // feat/plantillas_whatsapp_mejoras F10: crear y editar en su página (el menú sigue a la vista).
  'whatsapp_templates_new',
  'whatsapp_templates_edit',
  'whatsapp_templates_show',
];
// De Ajustes › Casos y etapas: los motivos de cierre (de Ventas) y los de Servicio.
const CLOSE_REASONS = 'gestorTickets_close_reasons';
const TASK_OUTCOMES = 'gestorTickets_task_outcomes';
const SERVICE_CATALOGS = [
  'gestorTickets_types',
  'gestorTickets_classification',
  'gestorTickets_sla',
];
const CATALOG_CASE_SETTINGS = [
  CLOSE_REASONS,
  TASK_OUTCOMES,
  ...SERVICE_CATALOGS,
];
// Plan-Catalogo-Cotizaciones — pantallas propias de Ventas.
const SALES_ROUTES = [
  'collections', // Cobranza
  'billable_hours', // Horas por cobrar (F1.3)
  'travel_expenses', // Control de viáticos
  'route_today', // Venta en ruta
  'route_orders',
  'delivery_runs',
  'gestorTickets_quotes',
  'gestorTickets_quote_new',
  'gestorTickets_quote',
  'gestorTickets_sales_budgets', // Presupuesto (2026-12-03: de Inicio a Ventas)
  'unit_inventory', // Plan-Venta-Unidades U1 — Inventario de unidades
];
// Lo que define qué sabe y qué hace la IA, y las acciones que corren sin
// escribirlas a mano (automatizaciones y macros): pasa de Ajustes a Agentes IA.
const AI_TOOLS = [
  'knowledge_sources_list',
  'chatgpt_list',
  'website_sketch_list',
  'automation_list',
  'macros_wrapper',
];
const AI_TOOL_ROUTES = [...AI_TOOLS, 'macros_new', 'macros_edit'];
// En Ajustes «Agentes IA» (plantillas) solo redirigía a la lista de Agentes IA.
const DUPLICATED_SETTINGS = ['tracking_templates_list'];
// «Configuración de cuenta» vive dentro de Tu empresa (pestañas Datos, Marca y Asistente; 2026-12-01).
const MERGED_SETTINGS = ['general_settings_index'];
// Todo lo que sale de Ajustes (opciones y rutas).
const MOVED_SETTINGS = [
  ...CATALOG_SETTINGS,
  ...AI_TOOLS,
  ...DUPLICATED_SETTINGS,
];
const MOVED_SETTINGS_ROUTES = [
  ...CATALOG_SETTINGS_ROUTES,
  ...AI_TOOL_ROUTES,
  ...DUPLICATED_SETTINGS,
];

// El portal de soporte (páginas públicas donde el cliente abre casos) es configuración: en
// Ajustes, como opción propia junto a «Casos y etapas» (2026-11-28; antes en Servicio).
const SUPPORT_PORTALS = 'gestorTickets_portals';
// Lo que sale de Ajustes › Casos y etapas hacia las áreas, Catálogos o su propia opción.
const MOVED_CASE_SETTINGS = [SUPPORT_PORTALS, ...CATALOG_CASE_SETTINGS];
// El puntaje de tareas («Mi día») es una regla, no una lista: se queda en
// Ajustes, como opción propia (ordena tareas, no es configuración de casos).
const TASK_SCORING = 'gestorTickets_task_settings';
const QUOTE_FORMATS = 'gestorTickets_quote_formats';
// El Centro de ayuda (`accounts/:id/portals...`) trae su propio menú interno.
const HELP_CENTER_PATH = /\/accounts\/\d+\/portals(\/|$)/;

const routeName = route => (route && route.name) || '';

// Clase de la pantalla de casos en la que se está (null fuera de ellas).
export const caseClassOf = (route, accountId) => {
  const name = routeName(route);
  if (CLASS_ROUTES.includes(name)) return route.params.caseClass;
  if (name === 'gestorTickets_detail') return lastCaseClass(accountId);
  return null;
};

// Clase a la que llevan los enlaces de Servicio: la de la pantalla actual, o la
// última usada que no sea Comercial.
const serviceClass = (route, accountId) => {
  const current = caseClassOf(route, accountId);
  if (current && current !== COMMERCIAL) return current;
  const last = lastCaseClass(accountId);
  return last !== COMMERCIAL ? last : DEFAULT_CASE_CLASS;
};

// Las opciones tal como estaban en Ajustes (íconos, permisos y flags).
const settingsItems = (accountId, names) =>
  names
    .map(name =>
      settings(accountId).menuItems.find(item => item.toStateName === name)
    )
    .filter(Boolean);

const caseSettingsGroup = accountId =>
  gestorTickets(accountId).menuItems.find(item => item.collapsible);
const caseSettingsChildren = accountId =>
  (caseSettingsGroup(accountId) || {}).children || [];

// Las de Casos y etapas, con sus íconos (sus rutas ya son de administrador).
const caseSettingsItems = (accountId, names, labels = {}) =>
  caseSettingsChildren(accountId)
    .filter(child => names.includes(child.toStateName))
    .map(child => ({
      ...child,
      label: labels[child.toStateName] || child.label,
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
    }));

// Catálogos, en el orden que pidió el usuario (2026-11-28). Cada quien ve solo los que su
// permiso deja abrir (Secondary filtra por ruta).
// 2026-12-02: en 4 grupos plegables por para qué se usan (Ventas · Casos y servicio ·
// Comunicación · Datos generales). Un grupo sin opciones visibles no sale.
// 2026-12-03: «Productos y servicios» va arriba, fuera de los grupos, y al entrar a Catálogos «Ventas» sale abierto.
// 2026-12-03: también «Respuestas predefinidas», suelta debajo de Productos y servicios.
const CATALOG_TOP = ['gestorTickets_catalog', 'canned_list'];
const CATALOG_GROUPS = [
  {
    key: 'sales',
    icon: 'briefcase',
    label: 'CATALOG_GROUP_SALES',
    defaultOpen: true,
    items: [
      'organization_catalogs',
      'product_catalogs',
      'sales_conditions',
      'contract_types',
      'route_fleet',
      'appointment_types', // 2026-12-09: de Casos y servicio a Ventas (a pedido)
    ],
  },
  {
    key: 'service',
    icon: 'content-settings',
    label: 'CATALOG_GROUP_SERVICE',
    items: [
      'gestorTickets_types',
      'gestorTickets_classification',
      'gestorTickets_sla',
      'gestorTickets_close_reasons',
      'gestorTickets_task_outcomes',
      'workshop_equipment_types',
      'obligation_types',
      'unit_types', // 2026-12-09: de Ventas a Casos y servicio (a pedido)
    ],
  },
  {
    key: 'communication',
    icon: 'chat-multiple',
    label: 'CATALOG_GROUP_COMMUNICATION',
    items: [
      'whatsapp_templates_index',
      'email_signatures',
      'follow_up_presets',
      'surveys_catalog',
    ],
  },
  {
    key: 'data',
    icon: 'tag',
    label: 'CATALOG_GROUP_DATA',
    items: ['labels_list', 'attributes_list'],
  },
];
const CATALOG_ORDER = [
  ...CATALOG_TOP,
  ...CATALOG_GROUPS.flatMap(group => group.items),
];
const byCatalogOrder = (a, b) =>
  CATALOG_ORDER.indexOf(a.toStateName) - CATALOG_ORDER.indexOf(b.toStateName);

const catalogItems = accountId => {
  const url = path => frontendURL(`accounts/${accountId}/${path}`);
  const items = [
    ...settingsItems(accountId, CATALOG_SETTINGS),
    {
      icon: 'book',
      label: 'CATALOG_PRODUCTS',
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
      toState: url('tickets/catalog'),
      toStateName: 'gestorTickets_catalog',
    },
    // Migración CRM Zeus — categorías, unidades, impuestos, retenciones, listas de precios y monedas del producto.
    {
      icon: 'library',
      label: 'PRODUCT_CATALOGS',
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
      toState: url('tickets/product-catalogs'),
      toStateName: 'product_catalogs',
    },
    // Condiciones de venta: Condiciones de pago | Condiciones generales (pestañas; las de las cotizaciones).
    {
      icon: 'receipt',
      label: 'SALES_CONDITIONS',
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
      toState: url('tickets/sales-conditions'),
      toStateName: 'sales_conditions',
    },
    // Migración CRM Zeus F3 — listas de la organización, monedas y ubicaciones.
    {
      icon: 'building-bank',
      label: 'ORGANIZATION_CATALOGS',
      toState: url('tickets/organization-catalogs'),
      toStateName: 'organization_catalogs',
    },
    ...caseSettingsItems(accountId, [CLOSE_REASONS, TASK_OUTCOMES]),
    ...caseSettingsItems(accountId, SERVICE_CATALOGS, {
      gestorTickets_classification: 'CATALOG_CLASSIFICATIONS',
      gestorTickets_sla: 'CATALOG_SLA_POLICIES',
    }),
    // Plan-Servicio-Taller-Equipos T1 — lo que recibe el taller.
    {
      icon: 'content-settings',
      label: 'EQUIPMENT_TYPES',
      capability: 'equipment',
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
      toState: url('tickets/equipment-types'),
      toStateName: 'workshop_equipment_types',
    },
    // Venta en ruta y reparto: una sola opción con pestañas Rutas · Camiones · Choferes.
    {
      icon: 'location',
      label: 'ROUTE_FLEET',
      capability: 'route_sales',
      toState: url('route-sales/fleet'),
      toStateName: 'route_fleet',
    },
    // Plan-Agenda-Citas — cómo se agenda cada cita (agentes, Dali, Agenda y página de reservas).
    {
      icon: 'calendar',
      label: 'APPOINTMENT_TYPES',
      toState: url('appointment-types'),
      toStateName: 'appointment_types',
    },
    // Plan-Encuestas — las encuestas, cuándo se mandan y qué pasa con una calificación baja.
    {
      icon: 'clipboard',
      label: 'SURVEYS_CATALOG',
      capability: 'surveys',
      toState: url('surveys'),
      toStateName: 'surveys_catalog',
    },
    // Plan-Venta-Unidades U1 — tipos de unidad (Auto, Lote, Propiedad…) con sus campos.
    {
      icon: 'content-settings',
      label: 'UNIT_TYPES',
      capability: 'unit_inventory',
      toState: url('unit-types'),
      toStateName: 'unit_types',
    },
    // Las firmas de los correos de campaña, con imagen y texto.
    {
      icon: 'mail',
      label: 'EMAIL_SIGNATURES',
      toState: url('email-signatures'),
      toStateName: 'email_signatures',
      area: 'campaigns',
    },
    // Las recetas del Seguimiento IA (antes pestaña de «Cómo habla tu empresa»).
    {
      icon: 'clipboard',
      label: 'FOLLOW_UP_PRESETS',
      toState: url('tracking-dashboard/follow-up-templates'),
      toStateName: 'follow_up_presets',
      meta: { permissions: ['administrator'] },
    },
    // Plan-Organizador-Sectores F2 — las obligaciones que se atienden por los clientes (contadores).
    {
      icon: 'calendar-clock',
      label: 'OBLIGATION_TYPES',
      capability: 'obligations',
      toState: url('tickets/obligation-types'),
      toStateName: 'obligation_types',
    },
    {
      icon: 'document',
      label: 'CONTRACT_TYPES',
      capability: 'contracts',
      toState: url('contracts/types'),
      toStateName: 'contract_types',
    },
  ];
  return items.sort(byCatalogOrder);
};

// Los catálogos en sus grupos. Cada opción conserva su permiso, capacidad y flag:
// Secondary las filtra una por una (`childrenByAccess`) y quita el grupo que queda vacío.
const catalogGroups = accountId => {
  const items = catalogItems(accountId);
  const top = items.filter(item => CATALOG_TOP.includes(item.toStateName));
  const groups = CATALOG_GROUPS.map(group => ({
    icon: group.icon,
    label: group.label,
    hasSubMenu: true,
    collapsible: true,
    defaultOpen: !!group.defaultOpen,
    childrenByAccess: true,
    toState: `catalog_group_${group.key}`,
    toStateName: group.items[0],
    children: items
      .filter(item => group.items.includes(item.toStateName))
      .map(item => ({
        ...item,
        id: `catalog-${item.toStateName}`,
        translate: true,
      })),
  }));
  return [...top, ...groups];
};

// Una sola opción por área para sus casos: adentro se elige la forma de ver
// (Lista | Tablero | Dashboard, ver CaseClassSwitcher) y la opción vuelve a
// la última usada. Se marca activa en las tres vistas y en el detalle.
const casesItem = (accountId, caseClass, label, fallbackView) => {
  const view = lastCaseView(accountId, caseClass, fallbackView);
  return {
    icon: 'list',
    label,
    featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
    toState: frontendURL(`accounts/${accountId}/tickets/${caseClass}/${view}`),
    toStateName: CLASS_VIEW_ROUTES[view],
    activeRoutes: [...CLASS_ROUTES, 'gestorTickets_detail'],
  };
};

export const primaryMenuV2 = (accountId, route) => {
  const url = path => frontendURL(`accounts/${accountId}/${path}`);
  const serviceView = lastCaseView(
    accountId,
    serviceClass(route, accountId),
    'list'
  );
  const salesView = lastCaseView(accountId, COMMERCIAL, 'board');
  return [
    {
      icon: 'home',
      key: 'inicio',
      label: 'HOME_SUMMARY',
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
      toState: url('start'),
      toStateName: 'my_summary',
    },
    {
      icon: 'chat',
      key: 'conversations',
      label: 'CONVERSATIONS',
      toState: url('dashboard'),
      toStateName: 'home',
    },
    // 2026-12-09: Clientes va debajo de Conversaciones.
    {
      icon: 'book-contacts',
      key: 'contacts',
      label: 'CLIENTS',
      featureFlag: FEATURE_FLAGS.CRM,
      // La primera opción del menú: Organizaciones.
      toState: url('organizations'),
      toStateName: 'organizations_list',
    },
    // 2026-12-03: ya no hay «Agenda» en el menú principal: Mi día y Tareas son pestañas de Mi resumen, Reportes y
    // Mis visitas están en Inicio y el calendario en los accesos de arriba.
    {
      icon: 'heart-handshake',
      key: 'ventas',
      label: 'SALES',
      // Abre la primera opción del menú (Oportunidades, en su última vista); sin casos,
      // el Embudo de contactos.
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
      toState: url(`tickets/${COMMERCIAL}/${salesView}`),
      toStateName: CLASS_VIEW_ROUTES[salesView],
      alternatives: [
        {
          featureFlag: null,
          toState: url('kanban'),
          toStateName: 'kanban_dashboard',
        },
      ],
    },
    {
      icon: 'clipboard',
      key: 'servicio',
      label: 'SERVICE',
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
      // A la vista de su clase, no a `tickets`: el menú principal marca activo por
      // prefijo de la dirección y `tickets` también es prefijo de las de Ventas.
      // La vista es la última usada (Lista, Tablero o Dashboard), como en el submenú.
      toState: url(`tickets/${serviceClass(route, accountId)}/${serviceView}`),
      toStateName: CLASS_VIEW_ROUTES[serviceView],
    },
    // CrmZeus — lo traído de CRMZeus (sin feature flag: lo filtra el área de Ventas).
    // `hidden`: no se pinta el botón; se entra con Ctrl+L (atajo en Sidebar.vue).
    // Sigue en la lista para que el submenú y el área de acceso funcionen igual.
    {
      icon: 'briefcase',
      key: 'crmzeus',
      label: 'CRM_ZEUS',
      hidden: true,
      toState: url('crm-zeus/articles'),
      toStateName: 'crmzeus_articles',
    },
    {
      icon: 'megaphone',
      key: 'campaigns',
      label: 'CAMPAIGNS_V2',
      featureFlag: FEATURE_FLAGS.CAMPAIGNS,
      toState: url('tracking-dashboard/campaigns'),
      toStateName: 'contact_trackings_campaigns',
    },
    {
      icon: 'bot',
      key: 'agentes',
      label: 'AI_AGENTS',
      featureFlag: FEATURE_FLAGS.CAMPAIGNS,
      // Abre en «Agentes listos» (la primera del submenú).
      toState: url('tracking-dashboard/ready-agents'),
      toStateName: 'ready_agents',
    },
    // 2026-12-09: Catálogos va debajo de Agentes IA.
    // Abre el primer catálogo que la persona puede ver (Sidebar#resolveAlternative
    // revisa función y permiso); sin ninguno, no sale.
    (() => {
      const [first, ...rest] = catalogItems(accountId);
      const target = ({ featureFlag, toState, toStateName }) => ({
        featureFlag,
        toState,
        toStateName,
      });
      return {
        icon: 'folder',
        key: 'catalogos',
        label: 'CATALOGS',
        ...target(first),
        alternatives: rest.map(target),
      };
    })(),
    {
      icon: 'arrow-trending-lines',
      key: 'reports',
      label: 'REPORTS',
      featureFlag: FEATURE_FLAGS.REPORTS,
      toState: url('reports'),
      toStateName: 'account_overview_reports',
    },
    // El Centro de ayuda ya no va en el menú principal: está en Agentes IA, junto a Bases de
    // conocimiento (sus artículos son una de las fuentes que leen los agentes).
    {
      icon: 'settings',
      key: 'settings',
      label: 'SETTINGS_V2',
      toState: url('settings'),
      toStateName: 'settings_home',
    },
    // Opciones ocultas (2026-12-03): herramientas nuestras que no ve el cliente en el menú. No se pinta el botón;
    // se entra con Ctrl+Shift+H (atajo en Sidebar.vue). Por ahora: Demostraciones (solo Administrador).
    {
      icon: 'cloud-backup',
      key: 'hidden_tools',
      label: 'HIDDEN_TOOLS',
      hidden: true,
      toState: url('settings/demo-kits'),
      toStateName: 'demo_kits',
    },
  ];
};

// Opciones ocultas: su propio menú, solo se llega con Ctrl+Shift+H.
const opcionesOcultas = accountId => ({
  parentNav: 'hidden_tools',
  routes: ['demo_kits'],
  menuItems: [
    // Demostraciones: exportar e importar kits de demo (agentes, catálogo, bandejas).
    {
      icon: 'cloud-backup',
      label: 'DEMO_KITS',
      toState: frontendURL(`accounts/${accountId}/settings/demo-kits`),
      toStateName: 'demo_kits',
      meta: { permissions: ['administrator'] },
    },
  ],
});

// Inicio: Mi resumen (con pestañas Resumen | Tareas | Notificaciones | Reglas de uso) y Mi negocio
// (Presupuesto pasó a Ventas). Los avisos sin leer salen en el ícono de Inicio y en la pestaña.
const inicio = accountId => ({
  parentNav: 'inicio',
  routes: [
    'my_summary',
    'notifications_index',
    'gestorTickets_business_summary',
    'academy',
    'crm_builder',
    'agent_tester', // Probar agentes: para cualquier usuario
    // Lo que era Agenda (2026-12-03): reportes, mis visitas y el calendario (accesos de arriba).
    'gestorTickets_task_reports',
    'field_route',
    'google_calendar',
    'my_sales_budget',
  ],
  // Las notificaciones son una pestaña de Mi resumen (?tab=notifications); su página
  // de siempre (/notifications) sigue abriendo y marca Inicio.
  menuItems: [
    {
      icon: 'home',
      label: 'MY_SUMMARY',
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
      toState: frontendURL(`accounts/${accountId}/start`),
      toStateName: 'my_summary',
    },
    // La agenda (calendario) en su lugar fijo, debajo de Mi resumen; arriba sigue el atajo «Calendario».
    {
      icon: 'calendar',
      label: 'AGENDA',
      featureFlag: FEATURE_FLAGS.GOOGLE_CALENDAR,
      toState: frontendURL(`accounts/${accountId}/google-calendar`),
      toStateName: 'google_calendar',
    },
    // Plan-Trabajo-Campo R2 — «Mis visitas» (pantalla para celular). Sin «Trabajo en campo» solo las visitas a
    // clientes de la agenda (vendedores); con ella, además las órdenes de los técnicos.
    {
      icon: 'location',
      label: 'FIELD_ROUTE',
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
      area: 'agenda',
      toState: frontendURL(`accounts/${accountId}/campo`),
      toStateName: 'field_route',
    },
    {
      icon: 'briefcase',
      label: 'MY_BUSINESS',
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
      toState: frontendURL(`accounts/${accountId}/tickets/summary`),
      toStateName: 'gestorTickets_business_summary',
      visibleGetter: 'caseTickets/getCanViewBusinessSummary',
    },
    // Mi presupuesto: mis metas y mi avance (Vendedor, Técnico, Consulta); Administrador y Supervisor lo ven en Ventas.
    {
      icon: 'arrow-trending-lines',
      label: 'MY_SALES_BUDGET',
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
      accessCheck: 'budgetOwn',
      toState: frontendURL(`accounts/${accountId}/tickets/my-budget`),
      toStateName: 'my_sales_budget',
    },
    // Antes en Agenda (2026-12-03); los ve quien tiene el área Agenda.
    // Reportes de cierre y llegadas, en dos pestañas.
    {
      icon: 'clipboard',
      label: 'TASK_REPORTS',
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
      area: 'agenda',
      toState: frontendURL(`accounts/${accountId}/tickets/task-reports`),
      toStateName: 'gestorTickets_task_reports',
    },
    // Academia Kontrolya: lecciones y ejercicios que la plataforma revisa sola.
    {
      icon: 'book',
      label: 'ACADEMY',
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
      toState: frontendURL(`accounts/${accountId}/academy`),
      toStateName: 'academy',
    },
    // Plan-Constructor-CRM — «Construye tu Kontrolya con Dali», debajo de Mi capacitación (solo el Administrador: lo
    // decide el meta de la ruta). Antes en Ajustes.
    {
      icon: 'wand',
      label: 'CRM_BUILDER',
      featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
      toState: frontendURL(`accounts/${accountId}/constructor`),
      toStateName: 'crm_builder',
    },
    // Probar agentes (1.0 y 2.0): cualquier usuario prueba los agentes «En prueba».
    {
      icon: 'chat-multiple',
      label: 'AGENT_TESTER',
      toState: frontendURL(`accounts/${accountId}/tracking-dashboard/tester`),
      toStateName: 'agent_tester',
    },
  ],
});

const conversationsV2 = accountId => {
  const base = conversations(accountId);
  return {
    ...base,
    routes: [...base.routes, 'inbox_view', 'inbox_view_conversation'],
    menuItems: [
      ...base.menuItems,
      {
        icon: 'mail-inbox',
        label: 'INBOX_VIEW_V2',
        featureFlag: FEATURE_FLAGS.INBOX_VIEW,
        toState: frontendURL(`accounts/${accountId}/inbox-view`),
        toStateName: 'inbox_view',
      },
      // «Agente IA» (Plan-Agente-IA-en-Conversaciones): lo que están atendiendo los agentes de IA; en la lista, el
      // combo «Agente IA» deja elegir uno (con cuántas tiene cada uno).
      {
        icon: 'bot',
        label: 'AI_AGENTS_CONVERSATIONS',
        toState: frontendURL(`accounts/${accountId}/dashboard?ai_agent=with`),
        toStateName: 'home',
        // Misma pantalla que «Todas las conversaciones»: solo se marca con su filtro (y aquélla, sin él).
        activeQuery: { ai_agent: 'with' },
      },
    ],
  };
};

const ventas = accountId => {
  return {
    parentNav: 'ventas',
    routes: [...KANBAN_ROUTES, ...SALES_ROUTES],
    matches: route =>
      KANBAN_ROUTES.includes(routeName(route)) ||
      SALES_ROUTES.includes(routeName(route)) ||
      caseClassOf(route, accountId) === COMMERCIAL,
    // Las oportunidades (Lista | Tablero | Dashboard adentro), los prospectos (qué
    // embudo ver se elige DENTRO del tablero; crearlos y configurarlos, en
    // Catálogos › Embudos de contactos) y las cotizaciones.
    menuItems: [
      casesItem(accountId, COMMERCIAL, 'OPPORTUNITIES', 'board'),
      {
        icon: 'kanban',
        label: 'CONTACT_FUNNEL',
        toState: frontendURL(`accounts/${accountId}/kanban`),
        toStateName: 'kanban_dashboard',
      },
      {
        icon: 'receipt', // ícono propio de cotizaciones (antes 'document', igual que otros)
        label: 'QUOTES',
        featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
        toState: frontendURL(`accounts/${accountId}/tickets/quotes`),
        toStateName: 'gestorTickets_quotes',
        activeRoutes: ['gestorTickets_quote_new', 'gestorTickets_quote'],
      },
      // Presupuesto de ventas: el de todos, para Administrador y Supervisor (los demás, «Mi presupuesto» en Inicio).
      {
        icon: 'arrow-trending-lines',
        label: 'SALES_BUDGET',
        featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
        accessCheck: 'budgetAll',
        toState: frontendURL(`accounts/${accountId}/tickets/budget`),
        toStateName: 'gestorTickets_sales_budgets',
      },
      // Venta en ruta y reparto (2026-12-01): una opción que se abre con la ruta del vendedor, los pedidos y los
      // repartos con liquidación (en el orden del día: se levanta, se surte, se entrega).
      {
        icon: 'location',
        label: 'ROUTE_SALES',
        capability: 'route_sales',
        hasSubMenu: true,
        collapsible: true,
        toState: 'route_sales_group',
        toStateName: 'route_today',
        children: [
          ['route_today', 'ROUTE_TODAY', 'route-day', 'location'],
          ['route_orders', 'ROUTE_ORDERS', 'route-orders', 'receipt'],
          ['delivery_runs', 'DELIVERY_RUNS', 'delivery-runs', 'send'],
        ].map(([name, label, path, icon]) => ({
          id: `route-sales-${name}`,
          label,
          icon,
          translate: true,
          toState: frontendURL(`accounts/${accountId}/${path}`),
          toStateName: name,
        })),
      },
      // Plan-Venta-Unidades U1 — piezas únicas que se venden una vez (autos, lotes, casas).
      {
        icon: 'archive', // 'grid' no existe en los íconos de la app (salía sin ícono)
        label: 'UNIT_INVENTORY',
        capability: 'unit_inventory',
        toState: frontendURL(`accounts/${accountId}/unit-inventory`),
        toStateName: 'unit_inventory',
      },
      // Cobranza: la cartera (Excel o sistema administrativo) y su agente
      {
        icon: 'building-bank',
        label: 'COLLECTIONS',
        capability: 'collections',
        toState: frontendURL(`accounts/${accountId}/collections`),
        toStateName: 'collections',
      },
      // Control de viáticos (2026-12-01): gastos de vendedores y choferes, anticipos, reembolsos y reportes.
      {
        icon: 'briefcase',
        label: 'TRAVEL_EXPENSES',
        capability: 'travel_expenses',
        toState: frontendURL(`accounts/${accountId}/travel-expenses`),
        toStateName: 'travel_expenses',
      },
      // Plan-Organizador-Sectores F1.3 — lo cobrable del mes por cliente.
      {
        icon: 'clock',
        label: 'BILLABLE_HOURS',
        // 2026-12-03: de base, pero sale hasta que la cuenta cobra por hora (algún cliente con tarifa o póliza con horas).
        capability: 'hourly_billing',
        toState: frontendURL(`accounts/${accountId}/billable-hours`),
        toStateName: 'billable_hours',
      },
    ],
  };
};

const FIELD_SERVICE_ROUTES = [
  'gestorTickets_dispatch',
  'gestorTickets_maintenance',
  'workshop_reception',
  'workshop_equipment',
];

const servicio = (accountId, route) => {
  const klass = serviceClass(route, accountId);
  return {
    parentNav: 'servicio',
    routes: [],
    matches: route_ => {
      // Plan-Trabajo-Campo R3/R4
      if (FIELD_SERVICE_ROUTES.includes(routeName(route_))) return true;
      const current = caseClassOf(route_, accountId);
      return !!current && current !== COMMERCIAL;
    },
    // Por uso diario: casos, recibir equipo (con el módulo Taller), equipos, agendar rutas,
    // mantenimientos (2026-11-28).
    menuItems: [
      casesItem(accountId, klass, 'SERVICE_CASES', 'list'),
      // Plan-Servicio-Taller-Equipos T2 — recibir un equipo en el taller. Sale con el módulo Taller; si falta activarlo
      // o definir qué equipos recibe, la pantalla lo dice (2026-12-17).
      {
        icon: 'mail-inbox',
        label: 'WORKSHOP_RECEPTION',
        capability: 'workshop',
        featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
        toState: frontendURL(`accounts/${accountId}/tickets/workshop/receive`),
        toStateName: 'workshop_reception',
      },
      // Los equipos de todos los clientes, con buscador por placas o serie.
      {
        icon: 'content-settings',
        label: 'EQUIPMENT',
        capability: 'equipment',
        featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
        toState: frontendURL(`accounts/${accountId}/tickets/equipment`),
        toStateName: 'workshop_equipment',
      },
      // Plan-Trabajo-Campo R3 — el día de los técnicos («Agendar rutas», antes «Despacho»).
      {
        icon: 'calendar-clock',
        label: 'DISPATCH',
        capability: 'field',
        featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
        accessCheck: 'dispatch',
        toState: frontendURL(`accounts/${accountId}/tickets/dispatch`),
        toStateName: 'gestorTickets_dispatch',
      },
      // Plan-Trabajo-Campo R4 — mantenimientos recurrentes de todos los clientes.
      {
        icon: 'arrow-clockwise',
        label: 'MAINTENANCE',
        capability: 'maintenance',
        featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
        toState: frontendURL(`accounts/${accountId}/tickets/maintenance`),
        toStateName: 'gestorTickets_maintenance',
      },
    ],
  };
};

// Dentro del Centro de ayuda manda su propio menú: este registro, sin opciones, solo marca
// Agentes IA en el menú principal (ahí vive el Centro de ayuda; Secondary no pinta un menú vacío).
const centroDeAyuda = () => ({
  parentNav: 'agentes',
  routes: [],
  matches: route => HELP_CENTER_PATH.test((route && route.path) || ''),
  menuItems: [],
});

// Informes: primero la foto del negocio y los dashboards de cada área (en el
// orden del menú; llevan a la misma pantalla que su botón «Dashboard»), luego,
// plegado, el detalle de conversaciones de Chatwoot con nombres claros. El SLA
// de Chatwoot sale del menú (se confunde con el SLA de Servicio).
// Informes (2026-12-07): sin «Bot» (medía el bot de Chatwoot, no los agentes de Kontrolya; su ruta sigue). Por equipo,
// Por etiqueta y Satisfacción solo si la cuenta tiene equipos, etiquetas o la encuesta prendida en alguna bandeja.
const REPORTS_GROUP = [
  ['account_overview_reports', 'REPORTS_LIVE'],
  ['conversation_reports', 'REPORTS_CONVERSATION'],
  ['agent_reports', 'REPORTS_BY_AGENT'],
  ['team_reports', 'REPORTS_BY_TEAM', 'getUsesTeamReports'],
  ['inbox_reports', 'REPORTS_BY_INBOX'],
  ['label_reports', 'REPORTS_BY_LABEL', 'getUsesLabelReports'],
  ['csat_reports', 'REPORTS_CSAT_V2', 'getUsesCsatReports'],
];

const informes = (accountId, route) => {
  const base = reports(accountId);
  const byName = name => base.menuItems.find(item => item.toStateName === name);
  const dashboard = (toState, toStateName, label) => ({
    icon: 'arrow-trending-lines',
    label,
    featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
    toState: frontendURL(`accounts/${accountId}/${toState}`),
    toStateName,
  });
  return {
    ...base,
    routes: [
      ...base.routes,
      'organizations_dashboard',
      'case_ratings',
      'profitability',
      'control_boards',
      'conversation_analysis',
      'route_sales_report',
    ],
    menuItems: [
      byName('business_summary_reports'),
      // Tablero de control (Plan-Informes-BI, 2026-12-11): los tableros guardados con sus semáforos (módulo).
      {
        icon: 'arrow-trending-lines',
        label: 'CONTROL_BOARDS',
        capability: 'control_board',
        toState: frontendURL(`accounts/${accountId}/control-boards`),
        toStateName: 'control_boards',
      },
      dashboard(
        `tickets/${COMMERCIAL}/metrics`,
        CLASS_VIEW_ROUTES.metrics,
        'SALES_DASHBOARD'
      ),
      dashboard(
        `tickets/${serviceClass(route, accountId)}/metrics`,
        CLASS_VIEW_ROUTES.metrics,
        'SERVICE_DASHBOARD'
      ),
      // Venta en ruta: efectividad por vendedor y repartos por chofer.
      {
        icon: 'location',
        label: 'ROUTE_SALES_REPORT',
        capability: 'route_sales',
        toState: frontendURL(`accounts/${accountId}/route-sales-report`),
        toStateName: 'route_sales_report',
      },
      // Plan-Organizador-Sectores F1.5 — lo que calificaron los clientes al cerrar sus casos.
      {
        icon: 'star-emphasis',
        label: 'CASE_RATINGS',
        capability: 'case_survey',
        toState: frontendURL(`accounts/${accountId}/case-ratings`),
        toStateName: 'case_ratings',
      },
      // Plan-Organizador-Sectores F2 — lo que deja cada cliente (ingreso contra horas × costo).
      {
        icon: 'arrow-trending-lines',
        label: 'PROFITABILITY',
        capability: 'profitability',
        toState: frontendURL(`accounts/${accountId}/profitability`),
        toStateName: 'profitability',
      },
      // Plan-Organizaciones O5 — prospectos y clientes.
      {
        ...dashboard(
          'organizations-dashboard',
          'organizations_dashboard',
          'CLIENTS_DASHBOARD'
        ),
        featureFlag: undefined,
      },
      {
        ...dashboard(
          'tracking-dashboard/metrics',
          'contact_trackings_metrics',
          'CAMPAIGNS_DASHBOARD_REPORT'
        ),
        featureFlag: FEATURE_FLAGS.CAMPAIGNS,
      },
      {
        icon: 'chat',
        label: 'REPORTS_GROUP_CONVERSATIONS',
        hasSubMenu: true,
        collapsible: true,
        toState: 'reports_group_conversations',
        toStateName: 'account_overview_reports',
        children: [
          // Lo que Dali encuentra en las conversaciones, primero del grupo: los mismos que ven Mi negocio.
          {
            id: 'report-conversation_analysis',
            label: 'CONVERSATION_ANALYSIS',
            icon: 'wand',
            translate: true,
            wrapLabel: true,
            visibleGetter: 'caseTickets/getCanViewBusinessSummary',
            toState: frontendURL(`accounts/${accountId}/conversation-analysis`),
            toStateName: 'conversation_analysis',
          },
          ...REPORTS_GROUP.filter(([name]) => byName(name)).map(
            ([name, label, visibleGetter]) => {
              const item = byName(name);
              return {
                id: `report-${name}`,
                label,
                icon: item.icon,
                translate: true,
                wrapLabel: true,
                visibleGetter,
                featureFlag: item.featureFlag,
                toState: item.toState,
                toStateName: name,
              };
            }
          ),
        ],
      },
    ].filter(Boolean),
  };
};

// Clientes = lo de Contactos + las organizaciones (prospectos y clientes) + los
// contratos (sus tipos y los atributos personalizados están en Catálogos).
const clientes = accountId => {
  const base = contacts(accountId);
  return {
    ...base,
    routes: [
      ...base.routes,
      'organizations_list',
      'organization_detail',
      'contracts_list',
      'obligations_board',
      'client_payments', // Pagos del cliente: pestaña de Obligaciones
      'survey_results', // Plan-Encuestas
    ],
    // Primero las organizaciones (prospectos y clientes), luego sus contactos.
    menuItems: [
      // Plan-Organizaciones O1 — prospectos y clientes con sus contactos
      {
        icon: 'building-bank',
        label: 'ORGANIZATIONS',
        toState: frontendURL(`accounts/${accountId}/organizations`),
        toStateName: 'organizations_list',
        activeRoutes: ['organization_detail'],
      },
      // «Contactos» y no «Todos los contactos» (el mismo ítem de Contactos).
      ...base.menuItems.map(item =>
        item.toStateName === 'contacts_dashboard'
          ? { ...item, label: 'CONTACTS' }
          : item
      ),
      // Plan-Contratos R1 — servicios recurrentes de los clientes
      {
        icon: 'signature',
        label: 'CONTRACTS',
        toState: frontendURL(`accounts/${accountId}/contracts`),
        toStateName: 'contracts_list',
      },
      // Plan-Organizador-Sectores F2 — obligaciones del mes por cliente, documentos que mandan y pagos del cliente.
      {
        icon: 'document-list-clock',
        label: 'OBLIGATIONS',
        capability: 'obligations',
        toState: frontendURL(`accounts/${accountId}/tickets/obligations`),
        toStateName: 'obligations_board',
      },
      // Plan-Encuestas — cómo te califican tus clientes (NPS, satisfacción, temas, por persona).
      {
        icon: 'emoji',
        label: 'SURVEY_RESULTS',
        capability: 'surveys',
        toState: frontendURL(`accounts/${accountId}/survey-results`),
        toStateName: 'survey_results',
      },
    ],
  };
};

const catalogos = accountId => ({
  parentNav: 'catalogos',
  routes: [
    ...CATALOG_SETTINGS_ROUTES,
    ...CATALOG_CASE_SETTINGS,
    'gestorTickets_type_detail',
    'gestorTickets_catalog',
    'product_catalogs',
    'sales_conditions',
    'organization_catalogs',
    'workshop_equipment_types',
    'contract_types',
    'obligation_types',
    'follow_up_presets',
    'email_signatures',
    'route_fleet',
    'sales_routes',
    'surveys_catalog',
    'appointment_types',
    'unit_types', // faltaba: al entrar se escondía el menú de Catálogos (2026-12-09)
  ],
  menuItems: catalogGroups(accountId),
});

// Los dos menús salen del de Campañas de antes (mismos ítems, íconos y rutas) más
// lo de IA que estaba en Ajustes. Capitán (Captain, el producto externo de
// Chatwoot) ya no tiene acceso desde el menú: nuestros Agentes IA hacen lo mismo.
const campaignItem = (accountId, name, label) => ({
  ...campaigns(accountId).menuItems.find(item => item.toStateName === name),
  label,
});

const agentesIa = accountId => ({
  parentNav: 'agentes',
  routes: [
    'ready_agents',
    'ai_voice',
    'contact_trackings_agents',
    'contact_trackings_agent',
    'motor2_agent', // Motor 2.0
    'contact_trackings_assistant',
    'contact_trackings_dashboard',
    ...AI_TOOL_ROUTES,
    ...DUPLICATED_SETTINGS,
  ],
  menuItems: [
    // Agentes listos (puestos empaquetados) primero; los de siempre son «Agentes a medida».
    {
      icon: 'bot',
      label: 'READY_AGENTS',
      hasSubMenu: false,
      beta: true,
      featureFlag: FEATURE_FLAGS.CAMPAIGNS,
      toState: frontendURL(
        `accounts/${accountId}/tracking-dashboard/ready-agents`
      ),
      toStateName: 'ready_agents',
    },
    // «Cómo habla tu empresa»: lo general de Seguimiento IA y Agentes listos.
    {
      icon: 'chat-multiple',
      label: 'AI_VOICE',
      hasSubMenu: false,
      featureFlag: FEATURE_FLAGS.CAMPAIGNS,
      toState: frontendURL(
        `accounts/${accountId}/tracking-dashboard/company-voice`
      ),
      toStateName: 'ai_voice',
    },
    campaignItem(accountId, 'contact_trackings_agents', 'AI_AGENT_LIST'),
    campaignItem(accountId, 'contact_trackings_dashboard', 'TRACKINGS'),
    // Lo que saben: Bases de conocimiento y, junto, el Centro de ayuda (sus artículos son una fuente).
    ...settingsItems(accountId, ['knowledge_sources_list']),
    {
      icon: 'library',
      label: 'HELP_CENTER.TITLE',
      hasSubMenu: false,
      featureFlag: FEATURE_FLAGS.HELP_CENTER,
      toState: frontendURL(`accounts/${accountId}/portals`),
      toStateName: 'default_portal_articles',
    },
    ...settingsItems(
      accountId,
      AI_TOOLS.filter(name => name !== 'knowledge_sources_list')
    ),
  ],
});

const campanas = accountId => ({
  parentNav: 'campaigns',
  routes: [
    'contact_trackings_campaigns',
    'contact_trackings_campaign_detail',
    // Campaña con Vendedor IA: crear, modificar y resultados (si no, el menú no sale ahí)
    'campaigns2_new',
    'campaigns2_edit',
    'campaigns2_detail',
    'ongoing_campaigns',
    'one_off',
    'contact_trackings_metrics',
    'events_list',
    'event_detail',
  ],
  menuItems: [
    {
      ...campaignItem(accountId, 'contact_trackings_campaigns', 'CAMPAIGNS_AI'),
      activeRoutes: [
        'contact_trackings_campaign_detail',
        'campaigns2_new',
        'campaigns2_edit',
        'campaigns2_detail',
      ],
    },
    campaignItem(accountId, 'ongoing_campaigns', 'CAMPAIGNS_WEB'),
    campaignItem(accountId, 'one_off', 'CAMPAIGNS_SMS'),
    campaignItem(accountId, 'contact_trackings_metrics', 'CAMPAIGNS_DASHBOARD'),
    // Plan-Eventos E1 — confirmaron y asistieron, para hacerles campañas.
    {
      icon: 'calendar',
      label: 'EVENTS',
      capability: 'events',
      toState: frontendURL(`accounts/${accountId}/events`),
      toStateName: 'events_list',
      activeRoutes: ['event_detail'],
    },
  ],
});

// Ajustes = la configuración de antes + el puntaje de tareas de «Mi día» + la de
// casos (el mismo grupo colapsable que tenía el menú de Casos).
// Embudos de contactos (cómo se acomodan las conversaciones en su tablero): configuración,
// en Ajustes después de Bandejas (2026-11-28; antes estaba en Catálogos).
const contactFunnelsItem = accountId => ({
  icon: 'kanban',
  label: 'CONTACT_FUNNELS',
  toState: frontendURL(`accounts/${accountId}/settings/kanban`),
  toStateName: 'kanban_types_list',
  meta: { permissions: ['administrator'] },
});

const afterInboxes = (items, extra) => {
  const at = items.findIndex(i => i.toStateName === 'settings_inbox_list');
  return at === -1
    ? [...items, extra]
    : [...items.slice(0, at + 1), extra, ...items.slice(at + 1)];
};

const ajustes = accountId => {
  const base = settings(accountId);
  const caseGroup = caseSettingsGroup(accountId);
  return {
    ...base,
    routes: [
      ...base.routes.filter(name => !MOVED_SETTINGS_ROUTES.includes(name)),
      ...CASE_SETTINGS_ROUTES.filter(
        name => !MOVED_CASE_SETTINGS.includes(name)
      ),
      QUOTE_FORMATS,
      'business_profile',
      'kanban_types_list',
      SUPPORT_PORTALS,
    ],
    menuItems: [
      // Plan-Organizador-Sectores — a qué se dedica (sector), sus capacidades y cómo habla.
      {
        icon: 'building-bank',
        label: 'BUSINESS_PROFILE',
        toState: frontendURL(`accounts/${accountId}/settings/business`),
        toStateName: 'business_profile',
        activeRoutes: MERGED_SETTINGS,
        meta: { permissions: ['administrator'] },
      },
      ...afterInboxes(
        base.menuItems.filter(
          item =>
            !MOVED_SETTINGS.includes(item.toStateName) &&
            !MERGED_SETTINGS.includes(item.toStateName)
        ),
        contactFunnelsItem(accountId)
      ),
      // «Puntaje de tareas» es una pestaña de Reglas de uso (ya no va suelto en el menú).
      // Portal de soporte: configuración, junto a «Casos y etapas».
      ...caseSettingsItems(accountId, [SUPPORT_PORTALS], {
        [SUPPORT_PORTALS]: 'SUPPORT_PORTAL',
      }),
      // Cotizaciones › Formatos: cómo se ve la cotización (liga del cliente y PDF).
      {
        icon: 'document',
        label: 'QUOTE_FORMATS',
        featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
        toState: frontendURL(`accounts/${accountId}/tickets/quotes/formats`),
        toStateName: QUOTE_FORMATS,
      },
      // Demostraciones pasó a Opciones ocultas (Ctrl+Shift+H).
      ...(caseGroup
        ? [
            {
              ...caseGroup,
              children: caseGroup.children.filter(
                child =>
                  !MOVED_CASE_SETTINGS.includes(child.toStateName) &&
                  child.toStateName !== TASK_SCORING
              ),
              // Tipos de caso (su ruta de antes) pasó a Catálogos; Reglas también
              // es de administrador y mantiene el grupo gateado.
              toStateName: 'gestorTickets_rules',
              label: 'CASES_AND_STAGES',
              featureFlag: FEATURE_FLAGS.CASE_MANAGEMENT,
            },
          ]
        : []),
    ],
  };
};

// CrmZeus — organizaciones, artículos, cotizaciones y catálogos.
const crmZeus = accountId => ({
  parentNav: 'crmzeus',
  routes: [
    'crmzeus_organizations',
    'crmzeus_organization_new',
    'crmzeus_organization_edit',
    'crmzeus_articles',
    'crmzeus_article_new',
    'crmzeus_article_edit',
    'crmzeus_quotes',
    'crmzeus_quote_new',
    'crmzeus_quote_edit',
    'crmzeus_catalogs',
  ],
  // Organizaciones viejas ocultas: ya viven en Clientes › Organizaciones.
  menuItems: [
    {
      icon: 'tag',
      label: 'CRM_ZEUS_ARTICLES',
      toState: frontendURL(`accounts/${accountId}/crm-zeus/articles`),
      toStateName: 'crmzeus_articles',
    },
    {
      icon: 'receipt',
      label: 'CRM_ZEUS_QUOTES',
      toState: frontendURL(`accounts/${accountId}/crm-zeus/quotes`),
      toStateName: 'crmzeus_quotes',
    },
    {
      icon: 'library',
      label: 'CRM_ZEUS_CATALOGS',
      toState: frontendURL(`accounts/${accountId}/crm-zeus/catalogs`),
      toStateName: 'crmzeus_catalogs',
    },
  ],
});

// El orden importa: gana el primer menú cuya ruta coincide (los de `matches`
// van antes que los de lista de rutas).
export const getSidebarItemsV2 = (accountId, route) => ({
  primaryMenu: primaryMenuV2(accountId, route),
  secondaryMenu: [
    ventas(accountId),
    servicio(accountId, route),
    centroDeAyuda(),
    inicio(accountId),
    conversationsV2(accountId),
    clientes(accountId),
    informes(accountId, route),
    agentesIa(accountId),
    campanas(accountId),
    crmZeus(accountId),
    catalogos(accountId),
    opcionesOcultas(accountId),
    ajustes(accountId),
  ],
});
