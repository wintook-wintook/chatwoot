<!--
  @tickets_cases
  Vista de detalle de un CaseTicket — timeline + acciones. Tailwind + dark mode.
-->
<script>
import { canDo, getUserAccess } from 'dashboard/helper/accessHelper';
import InternalUseTag from '../organizations/InternalUseTag.vue';
import { mapGetters } from 'vuex';
import JourneyView from './JourneyView.vue';
import CaseActivity from './activity/CaseActivity.vue'; // Plan Actividad del caso
import CaseConversationsMenu from './activity/CaseConversationsMenu.vue';
import { toggleAssistant } from 'dashboard/helper/assistantState';
import CaseTicketInternalModal from './CaseTicketInternalModal.vue';
import AssignClientModal from './AssignClientModal.vue';
import TicketConversation from '../../components/contacts/CaseTicket/TicketConversation.vue';
import TicketTasks from '../../components/contacts/CaseTicket/TicketTasks.vue';
import TicketNotes from '../../components/contacts/CaseTicket/TicketNotes.vue';
import CaseInvestigateButton from './CaseInvestigateButton.vue';
import CaseFaultPanel from './CaseFaultPanel.vue'; // soporte: falla nuestra
// @tickets_cases — CRUD nativo de notas del contacto, se reusa tal cual.
// @tickets_cases — ficha del contacto, la misma que usa la pagina de Contactos.
import ContactInfoPanel from 'dashboard/routes/dashboard/contacts/components/ContactInfoPanel.vue';
import TicketMeetings from '../../components/contacts/CaseTicket/TicketMeetings.vue';
import MultiselectDropdown from 'shared/components/ui/MultiselectDropdown.vue';
import CaseRelations from './CaseRelations.vue';
import CaseTicketsAPI from 'dashboard/api/caseTickets';
import CaseMeetingsAPI from 'dashboard/api/caseMeetings';
import {
  SIMPLE_TRANSITION_TARGETS,
  toSimpleStatus,
} from '../../helper/caseSimpleStatus';
// Plan-Casos E1 — al abrir un caso, la navegación pasa a su clase.
import {
  CLASS_VIEW_ROUTES,
  caseClassOfTicket,
  classHasSla,
  lastCaseView,
  rememberCaseClass,
} from '../../helper/caseClasses';
// Plan-Clase-Comercial F4 — oportunidades: datos comerciales, resultado, posponer.
import CommercialPanel from './commercial/CommercialPanel.vue';
import OutcomeModal from './commercial/OutcomeModal.vue';
import CaseTasksOnCloseModal from './tasks/CaseTasksOnCloseModal.vue';
import PostponeModal from './commercial/PostponeModal.vue';
import WorkOrderPanel from './workOrder/WorkOrderPanel.vue'; // Plan-Clase-Orden-de-Trabajo F2a
import ServiceReportPanel from './workOrder/ServiceReportPanel.vue'; // Plan-Trabajo-Campo R1
import WorkshopPanel from './workshop/WorkshopPanel.vue'; // Plan-Servicio-Taller-Equipos
import PurchasesPanel from './purchases/PurchasesPanel.vue'; // Plan-Organizador-Sectores F1.4
import QuotesPanel from './quotes/QuotesPanel.vue'; // Plan-Catalogo-Cotizaciones
import ClientFilesPanel from 'dashboard/components/clientFiles/ClientFilesPanel.vue'; // Expediente del cliente
import { backKind, backPath } from './backLink';
import QuotesAPI from 'dashboard/api/quotes';
import ProjectPanel from './project/ProjectPanel.vue'; // Plan-Clase-Proyecto P1
import ProjectChildren from './project/ProjectChildren.vue'; // Plan-Clase-Proyecto P2
import ProjectTimeline from './project/ProjectTimeline.vue'; // Plan-Clase-Proyecto P3
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import {
  classFlagOn,
  creatableTypes,
  typesOfClass,
} from 'dashboard/helper/caseClasses';
import { WORK_ORDER_CLASS } from 'dashboard/helper/caseWorkOrder';
import CaseConversationActions from './conversation/CaseConversationActions.vue';
import StageAdvanceBanner from './stage/StageAdvanceBanner.vue';
import PolicyBalanceBanner from './contracts/PolicyBalanceBanner.vue'; // F1.2 lo incluido
import CaseStatusMenu from './stage/CaseStatusMenu.vue'; // «Cambiar estado ▾» (cabecera y Avance)
import ClientPortalLinkCard from 'dashboard/components/clientPortal/ClientPortalLinkCard.vue'; // tareas con el cliente
import SurveyOpinion from 'dashboard/components/surveys/SurveyOpinion.vue'; // Plan-Encuestas

// Plan Actividad del caso (P3) — pestañas siempre a la vista; las demás, en «Más».
// En este orden en la barra: Actividad, Pendientes, Conversación y Avance (fija).
// 'workshop' solo existe en las órdenes de taller (Plan-Servicio-Taller-Equipos).
const MAIN_TABS = ['activity', 'workshop', 'pending', 'detail', 'journey'];
// Pestañas que ya no existen y a dónde llevan ahora.
const TAB_ALIASES = {
  tasks: 'pending',
  meetings: 'pending',
  contact_notes: 'activity',
};

export default {
  name: 'TicketDetail',
  components: {
    InternalUseTag,
    ClientPortalLinkCard,
    SurveyOpinion,
    CaseConversationActions,
    StageAdvanceBanner,
    PolicyBalanceBanner,
    CaseStatusMenu,
    JourneyView,
    CaseActivity,
    CaseConversationsMenu,
    CaseTicketInternalModal,
    AssignClientModal,
    TicketConversation,
    TicketTasks,
    TicketNotes,
    CaseInvestigateButton,
    CaseFaultPanel,
    ContactInfoPanel,
    TicketMeetings,
    MultiselectDropdown,
    CaseRelations,
    CommercialPanel,
    OutcomeModal,
    CaseTasksOnCloseModal,
    PostponeModal,
    WorkOrderPanel,
    ServiceReportPanel,
    WorkshopPanel,
    PurchasesPanel,
    QuotesPanel,
    ClientFilesPanel,
    ProjectPanel,
    ProjectChildren,
    ProjectTimeline,
  },
  props: {
    ticketId: { type: Number, required: true },
  },
  data() {
    return {
      // @tickets_cases — pestaña activa del detalle (Resumen / Avance / IA).
      // @tickets_cases — al abrir un ticket SIEMPRE se arranca en Avance.
      // Antes se recordaba la última pestaña en localStorage y podías caer en
      // Tareas o Notas de otro ticket sin haber visto el estado del actual.
      // Plan Actividad del caso — se arranca en Actividad (qué sigue y qué pasó).
      activeDetailTab: 'activity',
      // Descripción en la cabecera: un renglón; «Ver todo» la despliega ahí mismo.
      descExpanded: false,
      descOverflows: false,
      // Plan-Clase-Comercial F4 — cierre con resultado y posponer. Si vienen de
      // un salto de columna (moveToColumn), se completa ese mismo movimiento.
      showOutcomeModal: false,
      askingPendingTasks: false,
      quoteCount: 0, // Plan-Catalogo-Cotizaciones — contador de la pestaña
      outcomeQuotes: [], // cotizaciones vivas de la oportunidad (¿cuál aceptó?)
      outcomePreset: null,
      outcomeColumnId: null,
      showPostponeModal: false,
      postponeColumnId: null,
      // @tickets_cases — al llegar desde la bandeja de tareas con ?tab=notes… se
      // abre la pestaña Notas (filtrada por la tarea, o el modal de alta si
      // compose=1) en cuanto el ticket termina de cargar. { seq, taskId, compose }.
      entryNote: null,
      // @tickets_cases F2 — igual que entryNote, para ?tab=meetings.
      entryMeeting: null,
      // K1 — quién más está en el caso (reemplaza al bloqueo): señal cada 30 s.
      viewers: [],
      presenceTimer: null,
      showTransitionMenu: false,
      showMoreTabs: false, // Plan Actividad del caso (P3) — menú «Más ▾»
      pendingView: 'tasks', // P3 — sub-pestaña de Pendientes: 'tasks' | 'meetings' | 'recurring'
      activityTick: 0, // P4 — sube al guardar una tarea: la Actividad se recarga
      showPriorityMenu: false, // @tickets_cases P1 — prioridad inline
      showDueMenu: false, // @tickets_cases P4 — vencimiento inline
      dueDraft: '', // valor del input datetime-local
      taskCount: 0, // @tickets_cases P4 — total de tareas (badge del tab)
      taskPending: 0, // las que faltan: «Tareas 1/3»
      recurringCount: 0, // «Tareas que se repiten»: las que ya salieron en este caso
      recurringPending: 0,
      noteCount: 0, // @tickets_cases — total de notas internas (badge del tab)
      showContactPanel: false, // @tickets_cases — ficha del contacto abierta
      meetingCount: 0, // @tickets_cases F2 — total de reuniones (badge del tab)
      meetingPending: 0, // las agendadas que faltan: «Tareas agendadas 1/2»
      showEscalateModal: false,
      escalateForm: { team_id: '', reason: '' },
      // @tickets_cases — bitácora de notas internas
      // @tickets_cases — reapertura de ticket cerrado (motivo obligatorio)
      showReopenModal: false,
      // Plan-Clase-Orden-de-Trabajo F2b — «Crear orden de trabajo» desde este caso.
      showWorkOrderModal: false,
      workOrderTypeId: '',
      // Plan-Clase-Proyecto P2 — el mismo modal crea una orden o un proyecto.
      fromCaseTarget: 'work_order',
      isCreatingWorkOrder: false,
      showEditModal: false, // @tickets_cases — modal de edición del ticket
      showAssignClient: false, // «Ligar a un cliente» (caso interno)
      reopenReason: '',
      isReopening: false,
      // @tickets_cases — motivo opcional al cambiar de estado (osTicket)
      showReasonModal: false,
      pendingStatus: null,
      // @tickets_cases — columna del tipo elegida en el dropdown de estado (modo
      // simple); tras confirmar la transición, fija el puntero a esa columna.
      pendingColumnId: null,
      // @tickets_cases F5 (§11.2) — reuniones futuras del ticket al cambiar de
      // estado. El default de la casilla lo dicta el estado destino: `resolved` y
      // `validating` NO son terminales (la cita puede ser justo la de validación),
      // así que se ofrece desmarcada; `closed`/`cancelled` van marcadas.
      orphanMeetings: [],
      cancelOrphanMeetings: false,
      transitionReason: '',
      // 2E — relaciones entre tickets
      showRelationModal: false,
      showDeleteRelation: false,
      relationToDelete: null,
      relationForm: { relation_type: 'duplicate' },
      relationQuery: '',
      relationResults: [],
      relationSelected: null,
      isSearchingTickets: false,
      relationSearchTimer: null,
      // 2F — Problema / Cambio
      showDetailsModal: false,
      detailsForm: {},
      isSavingDetails: false,
      showRejectModal: false,
      rejectReason: '',
      showResolveProblemModal: false,
      propagateToIncidents: true,
      // 2G — cierre documentado
      showCloseModal: false,
      closeForm: {
        closure_type: 'resolved',
        closure_cause: '',
        closure_solution: '',
        customer_confirmed: false,
        // Plan-Clase-Orden-de-Trabajo F2a — conformidad de una orden.
        actual_hours: '',
        received_by: '',
        conformity_note: '',
      },
      // @tickets_cases — si el modal de cierre se abrió por un salto de columna
      // (moveToColumn) y no por el dropdown de estado, aquí va la columna destino
      // pendiente, para que confirmClose sepa completar el movimiento por columna.
      closeViaColumnMoveId: null,
      // 3C — respuesta sugerida desde KB
      replySuggestion: null,
      isSuggestingReply: false,
      replyCopied: false,
      // 3E — resumen + causa raíz
      summaryResult: null,
      isSummarizing: false,
      // 3D — detección de repetidos
      duplicateResult: null,
      isDetectingDuplicates: false,
      linkingDuplicateId: null,
      // 3F — seguimiento sugerido
      followUpResult: null,
      isFollowingUp: false,
      followUpCopied: false,
      // 2H — base de conocimiento
      showArticleModal: false,
      kbPortals: [],
      isGeneratingArticle: false,
      articleForm: {
        portal_id: '',
        category_id: '',
        title: '',
        content: '',
        published: false,
      },
    };
  },
  computed: {
    // Tareas con el cliente — de quién es el portal del caso: su organización o, sin ella, su contacto.
    portalOwner() {
      if (!this.ticket) return null;
      if (this.ticket.organization_id) {
        return { organization_id: this.ticket.organization_id };
      }
      return this.ticket.contact_id
        ? { contact_id: this.ticket.contact_id }
        : null;
    },
    ...mapGetters({
      getTicketById: 'caseTickets/getTicketById',
      getTicketEvents: 'caseTickets/getTicketEvents',
      getTicketRelations: 'caseTickets/getTicketRelations',
      relationsUiFlags: 'caseTickets/getRelationsUIFlags',
      uiFlags: 'caseTickets/getUIFlags',
      teams: 'teams/getTeams',
      agents: 'agents/getAgents',
      currentUserID: 'getCurrentUserID', // @tickets_cases — bloqueo de ticket
      caseTypes: 'caseTickets/getTypes',
      accountId: 'getCurrentAccountId',
      isFeatureEnabledonAccount: 'accounts/isFeatureEnabledonAccount',
    }),
    // Plan-Clase-Orden-de-Trabajo F2b — tipos de orden de la cuenta y si este
    // caso puede originar una (ticket de Soporte u oportunidad ganada).
    workOrderTypes() {
      return creatableTypes(typesOfClass(this.caseTypes, WORK_ORDER_CLASS));
    },
    canCreateWorkOrder() {
      if (!this.ticket || !this.workOrderTypes.length) return false;
      if (
        !this.isFeatureEnabledonAccount(
          this.accountId,
          FEATURE_FLAGS.CASE_WORK_ORDER
        )
      )
        return false;
      return (
        this.hasSla || (this.isCommercial && this.ticket.outcome === 'won')
      );
    },
    // Plan-Clase-Proyecto P2 — «Crear proyecto» solo desde una oportunidad ganada.
    projectTypes() {
      return creatableTypes(typesOfClass(this.caseTypes, 'project'));
    },
    canCreateProject() {
      if (!this.ticket || !this.projectTypes.length) return false;
      if (
        !classFlagOn(
          this.$store.getters,
          this.accountId,
          FEATURE_FLAGS.CASE_PROJECT
        )
      )
        return false;
      return this.isCommercial && this.ticket.outcome === 'won';
    },
    fromCaseTypes() {
      return this.fromCaseTarget === 'project'
        ? this.projectTypes
        : this.workOrderTypes;
    },
    // Textos del modal según lo que se crea (orden o proyecto).
    fromCaseBase() {
      return this.fromCaseTarget === 'project'
        ? 'CASE_TICKETS.PROJECT.FROM_CASE'
        : 'CASE_TICKETS.WORK_ORDER.FROM_CASE';
    },
    // Valores iniciales de «Programar visita»: la orden pone título, lugar y
    // técnico (el responsable) en el alta de la reunión.
    visitDefaults() {
      if (!this.isWorkOrder) return null;
      return {
        title: this.$t('CASE_TICKETS.WORK_ORDER.VISIT.DEFAULT_TITLE', {
          title: this.ticket.title,
        }),
        location: this.ticket.work_address || '',
        organizer_id: this.ticket.assignee_id || '',
      };
    },
    viewerNames() {
      return this.viewers.map(v => v.name).join(', ');
    },
    ticket() {
      return this.getTicketById(this.ticketId);
    },
    events() {
      return this.getTicketEvents(this.ticketId);
    },
    relations() {
      return this.getTicketRelations(this.ticketId);
    },
    relationTypeOptions() {
      return [
        'duplicate',
        'parent_child',
        'incident_problem',
        'incident_change',
        'change_problem',
      ];
    },
    // @tickets_cases 2F
    isProblem() {
      return this.ticket?.ticket_kind === 'problem';
    },
    isChange() {
      return this.ticket?.ticket_kind === 'change';
    },
    changeApprovalStatus() {
      return this.ticket?.change_approval_status || 'pending';
    },
    changeAttrs() {
      return this.ticket?.custom_attributes || {};
    },
    relatedIncidentsCount() {
      return this.relations.filter(
        r =>
          r.relation_type === 'incident_problem' && r.direction === 'incoming'
      ).length;
    },
    riskLevelOptions() {
      return ['low', 'medium', 'high'];
    },
    // @tickets_cases 2K — campos personalizados del tipo con su valor capturado.
    customFieldRows() {
      const defs = this.ticket?.case_type?.custom_fields || [];
      const attrs = this.ticket?.custom_attributes || {};
      return defs
        .filter(
          d => d.key in attrs && attrs[d.key] !== '' && attrs[d.key] !== null
        )
        .map(d => ({
          key: d.key,
          label: d.label,
          value:
            d.field_type === 'checkbox'
              ? this.$t(
                  attrs[d.key]
                    ? 'CASE_TICKETS.CUSTOM_FIELDS.YES'
                    : 'CASE_TICKETS.CUSTOM_FIELDS.NO'
                )
              : String(attrs[d.key]),
        }));
    },
    // @tickets_cases 3B — sugerencia de clasificación pendiente de aprobar.
    aiSuggestion() {
      const s = this.ticket?.ai_classification;
      if (!s || s.applied) return null;
      return s;
    },
    aiSuggestionRows() {
      const s = this.aiSuggestion;
      if (!s) return [];
      const rows = [];
      if (s.ticket_kind) {
        rows.push({
          label: this.$t('CASE_TICKETS.MODAL.TICKET_KIND_LABEL'),
          value: this.$t(`CASE_TICKETS.TICKET_KIND.${s.ticket_kind}`),
        });
      }
      if (s.impact) {
        rows.push({
          label: this.$t('CASE_TICKETS.MODAL.IMPACT_LABEL'),
          value: this.$t(`CASE_TICKETS.IMPACT.${s.impact}`),
        });
      }
      if (s.urgency) {
        rows.push({
          label: this.$t('CASE_TICKETS.MODAL.URGENCY_LABEL'),
          value: this.$t(`CASE_TICKETS.URGENCY.${s.urgency}`),
        });
      }
      if (s.affected_service_name) {
        rows.push({
          label: this.$t('CASE_TICKETS.MODAL.AFFECTED_SERVICE_LABEL'),
          value: s.affected_service_name,
        });
      }
      if (s.category_name) {
        rows.push({
          label: this.$t('CASE_TICKETS.MODAL.CATEGORY_LABEL'),
          value: s.category_name,
        });
      }
      return rows;
    },
    aiConfidencePct() {
      const c = this.aiSuggestion?.confidence;
      return c == null ? null : Math.round(c * 100);
    },
    // @tickets_cases 3C — ¿está activa la respuesta sugerida para este ticket?
    replyEnabled() {
      return !!this.ticket?.ai_actions?.reply;
    },
    // @tickets_cases 3E — ¿está activo el resumen/causa raíz?
    summarizeEnabled() {
      return !!this.ticket?.ai_actions?.summarize;
    },
    // Investigador de soporte (solo la cuenta de Kontrolya).
    investigateEnabled() {
      return !!this.ticket?.ai_actions?.investigate;
    },
    // @tickets_cases 3D — ¿está activa la detección de repetidos?
    duplicateEnabled() {
      return !!this.ticket?.ai_actions?.duplicate;
    },
    // @tickets_cases 3F — ¿está activo el seguimiento sugerido?
    followUpEnabled() {
      return !!this.ticket?.ai_actions?.follow_up;
    },
    // Seguimiento pendiente redactado por el job programado (si lo hay).
    pendingFollowUp() {
      return this.ticket?.ai_follow_up || null;
    },
    // Texto a mostrar: el generado on-demand, o el pendiente del job.
    followUpMessage() {
      return (
        this.followUpResult?.message || this.pendingFollowUp?.message || ''
      );
    },
    // @tickets_cases — ¿hay alguna acción de IA activa? (define la pestaña IA)
    hasAiCards() {
      return (
        this.replyEnabled ||
        this.summarizeEnabled ||
        this.duplicateEnabled ||
        this.followUpEnabled
      );
    },
    // @tickets_cases — pestañas del detalle (la de IA solo si hay acciones).
    detailTabs() {
      // @tickets_cases P2 — la conversación ahora vive en el propio Resumen
      // (columna izquierda), ya no como pestaña aparte.
      // @tickets_cases — Avance (Recorrido) es la pestaña principal y va primero.
      // Plan Actividad del caso — Actividad va primero: todo lo que pasó.
      const tabs = [
        {
          key: 'activity',
          label: this.$t('CASE_TICKETS.DETAIL_TABS.ACTIVITY'),
        },
        { key: 'journey', label: this.$t('CASE_TICKETS.DETAIL_TABS.JOURNEY') },
      ];
      // @tickets_cases — Notas internas como pestaña propia, entre Avance y Tareas.
      tabs.push({
        key: 'notes',
        label: this.$t('CASE_TICKETS.DETAIL_TABS.NOTES'),
        count: this.noteCount,
      });
      // Plan Actividad del caso (P3) — Tareas y Tareas agendadas van juntas en
      // «Pendientes». «Notas del contacto» ya no va en el caso: vive en la
      // ficha del contacto.
      tabs.push({
        key: 'pending',
        label: this.$t('CASE_TICKETS.DETAIL_TABS.PENDING'),
        // «Pendientes» cuenta solo lo que falta (tareas y tareas agendadas por hacer).
        count: this.taskPending + this.meetingPending + this.recurringPending,
      });
      // Casos vinculados (duplicado, padre/hijo, la orden o el proyecto que nació de
      // aquí…), como «Casos del proyecto» en los proyectos, que ya tienen la suya.
      if (!this.isProject) {
        tabs.push({
          key: 'relations',
          label: this.$t('CASE_TICKETS.DETAIL_TABS.RELATIONS'),
          count: this.relations.length,
        });
      }
      // Plan-Clase-Proyecto P1 — datos del proyecto, después de Tareas agendadas,
      // y P2 — sus casos (órdenes y tickets).
      if (this.isProject) {
        tabs.push({
          key: 'project',
          label: this.$t('CASE_TICKETS.DETAIL_TABS.PROJECT'),
        });
        tabs.push({
          key: 'project_cases',
          label: this.$t('CASE_TICKETS.DETAIL_TABS.PROJECT_CASES'),
          count: this.ticket?.project_summary?.children_total || 0,
        });
      }
      // Plan-Clase-Orden-de-Trabajo — «Conceptos» de la orden (dirección, horas,
      // facturable, materiales y conformidad), después de Tareas agendadas.
      // Plan-Servicio-Taller-Equipos — «Taller»: equipo, recepción, lecturas y refacciones, a la vista.
      if (this.ticket?.workshop) {
        tabs.push({ key: 'workshop', label: this.$t('WORKSHOP.PANEL.TITLE') });
      }
      // Plan-Organizador-Sectores F1.4 — pedidos al proveedor de una venta (capacidad «Pedido al proveedor»).
      if (this.showPurchases) {
        tabs.push({ key: 'purchases', label: this.$t('PURCHASES.TITLE') });
      }
      if (this.isWorkOrder) {
        tabs.push({
          key: 'concepts',
          label: this.$t('CASE_TICKETS.DETAIL_TABS.CONCEPTS'),
          count: this.ticket?.work_order_items?.length || 0,
        });
      }
      // Plan-Catalogo-Cotizaciones — sus cotizaciones (oportunidad) o las que
      // salieron del caso (proyecto, orden, soporte).
      if (this.ticket?.contact_id) {
        tabs.push({
          key: 'quotes',
          label: this.$t('QUOTES.PANEL.TITLE'),
          count: this.quoteCount,
        });
      }
      // Expediente del cliente (2026-12-10) — todos los archivos del caso.
      tabs.push({ key: 'files', label: this.$t('CLIENT_FILES.TITLE') });
      // @tickets_cases — el Resumen ya no muestra info (vive en el header); su
      // contenido real es la conversación, así que la pestaña se llama así.
      tabs.push({
        key: 'detail',
        label: this.$t('CASE_TICKETS.DETAIL_TABS.CONVERSATION'),
      });
      if (this.hasAiCards) {
        tabs.push({ key: 'ai', label: this.$t('CASE_TICKETS.DETAIL_TABS.AI') });
      }
      return tabs;
    },
    activeDetailTabIndex() {
      // Las pestañas viejas (tasks, meetings…) caen en su lugar nuevo.
      const key = TAB_ALIASES[this.activeDetailTab] || this.activeDetailTab;
      const idx = this.detailTabs.findIndex(t => t.key === key);
      return idx === -1 ? 0 : idx;
    },
    // Clave de la pestaña realmente visible (autocorrige si la guardada ya no existe).
    currentTabKey() {
      return this.detailTabs[this.activeDetailTabIndex]?.key || 'detail';
    },
    // Plan Actividad del caso (P3) — a la vista solo Actividad, Pendientes y
    // Conversación; el resto en «Más ▾». Si la abierta es de «Más», se ve
    // también en la barra para saber dónde estás.
    moreTabs() {
      return this.detailTabs.filter(t => !MAIN_TABS.includes(t.key));
    },
    barTabs() {
      const main = this.detailTabs
        .filter(t => MAIN_TABS.includes(t.key))
        .sort((a, b) => MAIN_TABS.indexOf(a.key) - MAIN_TABS.indexOf(b.key));
      const open = this.moreTabs.find(t => t.key === this.currentTabKey);
      return open ? [...main, open] : main;
    },
    // Registrar desde la barra: cerrado solo se deja nota o mensaje (las tareas
    // y la agenda se congelan).
    registerActions() {
      const all = [
        { kind: 'note', icon: 'document' },
        { kind: 'task', icon: 'checkmark-circle', frozen: false },
        { kind: 'meeting', icon: 'calendar-clock', frozen: false },
        { kind: 'message', icon: 'chat' },
      ];
      return this.isFrozen ? all.filter(a => a.frozen !== false) : all;
    },
    pendingViews() {
      return [
        {
          key: 'tasks',
          icon: 'checkmark-circle',
          label: this.$t('CASE_TICKETS.DETAIL_TABS.TASKS'),
          count: this.taskCount,
          pending: this.taskPending,
        },
        {
          key: 'meetings',
          icon: 'calendar-clock',
          label: this.$t('CASE_TICKETS.DETAIL_TABS.MEETINGS'),
          count: this.meetingCount,
          pending: this.meetingPending,
        },
        {
          key: 'recurring',
          icon: 'arrow-clockwise',
          label: this.$t('CASE_TICKETS.DETAIL_TABS.RECURRING'),
          count: this.recurringCount,
          pending: this.recurringPending,
        },
      ];
    },
    barTabIndex() {
      return Math.max(
        0,
        this.barTabs.findIndex(t => t.key === this.currentTabKey)
      );
    },
    // @tickets_cases — el contacto completo para la ficha lateral. Lo sirve el
    // store de contactos; se carga al abrir el panel, no antes.
    contactRecord() {
      const contactId = this.ticket?.contact_id;
      if (!contactId) return {};
      return this.$store.getters['contacts/getContact'](contactId) || {};
    },
    // @tickets_cases — nombre y organización para el encabezado. Los campos que
    // vienen dentro del ticket son una foto del momento en que se cargó el caso,
    // así que al editar el contacto quedaban viejos. Cuando el store ya tiene el
    // contacto, manda ese: refleja la edición al instante. Si el store lo tiene,
    // se le cree por completo — si le borraron la empresa, debe desaparecer, no
    // reaparecer desde la copia vieja del ticket.
    contactDisplayName() {
      const c = this.contactRecord;
      if (c && c.id) return c.name || '';
      return this.ticket?.contact_name || '';
    },
    // Organización del caso (Plan-Organizaciones); si no tiene, la empresa del contacto.
    // «Uso interno»: la organización del caso es la propia empresa.
    internalOrg() {
      return (
        !!this.ticket?.organization_id &&
        this.$store.getters['accounts/isInternalOrg'](
          this.accountId,
          this.ticket.organization_id
        )
      );
    },
    // La organización del caso (el campo «Empresa» del contacto ya no se usa).
    headerOrganization() {
      return this.ticket?.organization_name || '';
    },
    // @tickets_cases 2G
    isClosed() {
      return this.ticket?.status === 'closed';
    },
    // @tickets_cases — congelado y permiso de reapertura los CALCULA el backend
    // (rol + ventana). Aquí no se reimplementa la regla, solo se lee.
    isFrozen() {
      return !!this.ticket?.is_frozen;
    },
    // Plan-Plantilla-Tareas-Etapa T3 — se terminaron las obligatorias de la etapa.
    // T4 — si todavía no, la línea dice cuántas lleva y qué pasa al terminar.
    stageAdvance() {
      const a = this.ticket?.stage_advance;
      if (!a || this.isFrozen) return null;
      return a;
    },
    stageColumnId() {
      return this.ticket?.case_type_column_id || null;
    },
    canReopen() {
      return !!this.ticket?.can_reopen;
    },
    closureTypeOptions() {
      return ['resolved', 'duplicate', 'not_applicable', 'cancelled'];
    },
    closeFormValid() {
      const f = this.closeForm;
      // Proyecto: el resumen de cierre es opcional.
      if (this.isProject) return true;
      // Orden de trabajo: horas reales + quién recibió (no causa/solución).
      if (this.isWorkOrder) {
        return f.actual_hours !== '' && !!String(f.received_by).trim();
      }
      return !!(
        f.closure_type &&
        f.closure_cause.trim() &&
        f.closure_solution.trim()
      );
    },
    // @tickets_cases 2H
    selectedPortalCategories() {
      const p = this.kbPortals.find(x => x.id === this.articleForm.portal_id);
      return p?.categories || [];
    },
    isFetchingList() {
      return this.uiFlags.isFetchingList;
    },
    isFetchingEvents() {
      return this.uiFlags.isFetchingEvents;
    },
    isTransitioning() {
      return this.uiFlags.isTransitioning;
    },
    // @tickets_cases — columnas configuradas del tipo del ticket (Opción A+).
    typeColumns() {
      return this.ticket?.case_type?.columns || [];
    },
    // La etapa donde está el caso (su columna) o, sin etapas, su estado.
    currentStage() {
      const status = this.ticket?.status;
      const columns = this.typeColumns;
      const column =
        columns.find(
          c =>
            c.id === this.ticket?.case_type_column_id &&
            (c.statuses || []).includes(status)
        ) || columns.find(c => (c.statuses || []).includes(status));
      return {
        id: column ? column.id : null,
        label: column ? column.label : this.statusLabel(status),
      };
    },
    // @tickets_cases — modo ITIL propio del tipo del ticket (ya no es un ajuste global).
    itilEnabled() {
      return !!this.ticket?.case_type?.itil_enabled;
    },
    // Opciones que ofrece el dropdown "Cambiar estado": { status, columnId, label,
    // viaColumnMove }.
    // - Modo ITIL: los 13 estados tal cual, uno a uno (can_transition_to).
    // - Modo simple: como una columna del tipo puede agrupar VARIOS estados ITIL
    //   (ej. "En proceso" = classified+assigned+in_diagnosis+in_progress+escalated),
    //   se ofrecen DOS clases de opción:
    //   (a) avanzar a otro estado que sigue dentro de la MISMA etapa actual (o que
    //       ninguna columna cubre) — sigue siendo una transición real de un paso,
    //       vía el dropdown/modal de siempre (transitionTo → runTransition).
    //   (b) saltar a OTRA etapa — una opción por columna destino, sin importar si
    //       el estado es alcanzable en un salto: el orden de columnas del tipo ES
    //       el flujo real, el backend decide el estado destino (moveToColumn, mismo
    //       endpoint `move` que ya usa el Kanban). Un ticket CANCELADO es la única
    //       y cerrado no llegan aquí: el menú se oculta y se reabren con su botón.
    //   Si el tipo no tiene columnas (ticket sin tipo), cae al filtro viejo.
    validTransitions() {
      const all = this.ticket?.can_transition_to || [];
      if (this.itilEnabled) {
        return all.map(status => ({
          status,
          columnId: null,
          label: this.statusLabel(status),
        }));
      }
      const currentStatus = this.ticket?.status;
      const columns = this.typeColumns;
      if (!columns.length) {
        return all
          .filter(s => SIMPLE_TRANSITION_TARGETS.includes(s))
          .map(status => ({
            status,
            columnId: null,
            label: this.statusLabel(status),
          }));
      }
      const columnOf = status =>
        columns.find(c => (c.statuses || []).includes(status));
      // La etapa actual es la columna donde ESTÁ el caso (su puntero), no la
      // primera que cubre su estado: varias etapas pueden compartir estado (en
      // el embudo, Calificado/Propuesta/Negociación son in_progress) y deducirla
      // por estado escondía Calificado aunque el caso estuviera en Propuesta.
      const pointed = columns.find(
        c =>
          c.id === this.ticket?.case_type_column_id &&
          (c.statuses || []).includes(currentStatus)
      );
      const currentColumn = pointed || columnOf(currentStatus);
      const options = [];
      all.forEach(status => {
        const col = columnOf(status);
        if (!col || (currentColumn && col.id === currentColumn.id)) {
          options.push({
            status,
            columnId: col ? col.id : null,
            label: this.statusLabel(status),
          });
        }
      });
      columns
        .filter(c => !currentColumn || c.id !== currentColumn.id)
        .forEach(c => {
          const freeMove = (c.statuses || []).includes(currentStatus);
          options.push({
            status: freeMove ? currentStatus : null,
            columnId: c.id,
            label: c.label,
            viaColumnMove: true,
          });
        });
      return options;
    },
    // @tickets_cases 2D — nivel y disponibilidad de escalamiento.
    escalationLabel() {
      const lvl = (this.ticket?.escalation_level || 0) + 1;
      return `N${lvl}`;
    },
    // Plan-Clase-Comercial F4 — oportunidad: sin SLA, nivel ni escalamiento.
    // Plan-Clase-Orden-de-Trabajo F1 — SLA, nivel y escalamiento son de Soporte
    // (CaseType::CLASS_CAPABILITIES): ni oportunidad ni orden de trabajo.
    hasSla() {
      return classHasSla(caseClassOfTicket(this.ticket));
    },
    isWorkOrder() {
      return !!this.ticket?.is_work_order;
    },
    isProject() {
      return !!this.ticket?.is_project;
    },
    // Proyecto al que pertenece el caso (null si no está dentro de uno).
    parentProject() {
      return this.ticket?.parent_project || null;
    },
    isCommercial() {
      return !!this.ticket?.is_commercial;
    },
    showPurchases() {
      return (
        this.isCommercial &&
        this.$store.getters['accounts/hasCapability'](
          this.accountId,
          'purchases'
        )
      );
    },
    // Plan-Casos E1 — «Volver» lleva a donde se abrió (`?back=`); abierto directo
    // (enlace, aviso), a la última vista que se usó de su clase, como el menú.
    backRoute() {
      if (this.returnPath) return this.returnPath;
      const caseClass = caseClassOfTicket(this.ticket);
      const view = lastCaseView(
        this.$route.params.accountId,
        caseClass,
        'list'
      );
      return { name: CLASS_VIEW_ROUTES[view], params: { caseClass } };
    },
    // Abierto desde otra pantalla (Métricas, Despacho, el contacto, una
    // cotización…) que mandó `?back=<ruta>`: «Volver» regresa ahí (backLink.js).
    returnPath() {
      return backPath(this.$route);
    },
    backLabel() {
      if (!this.returnPath) return this.$t('CASE_TICKETS.DETAIL.BACK');
      return this.$t(`CASE_TICKETS.BACK_TO.${backKind(this.returnPath)}`);
    },
    canEscalate() {
      const t = this.ticket;
      if (!t || !this.hasSla) return false;
      return (
        t.escalation_level < 2 && !['closed', 'cancelled'].includes(t.status)
      );
    },
    // @tickets_cases P1 — prioridades para el dropdown rápido.
    priorityOptions() {
      return ['low', 'medium', 'high', 'urgent'];
    },
    // @tickets_cases — asignación con el dropdown nativo de Chatwoot (avatar + buscador).
    agentsList() {
      // Sin «Asignar a otra persona» (Vendedor, Distribuidor…) solo sale él (2026-12-15; el servidor lo cumple).
      const access = getUserAccess(
        this.$store.getters.getCurrentUser,
        this.accountId
      );
      if (!canDo(access, 'reassign')) {
        return this.agents.filter(a => a.id === this.currentUserID);
      }
      return [
        { id: 0, name: this.$t('CASE_TICKETS.ASSIGN.NONE') },
        ...this.agents,
      ];
    },
    teamsList() {
      return [
        { id: 0, name: this.$t('CASE_TICKETS.ASSIGN.NONE') },
        ...this.teams,
      ];
    },
    assignedAgentItem() {
      return this.agents.find(a => a.id === this.ticket?.assignee_id) || {};
    },
    assignedTeamItem() {
      return this.teams.find(t => t.id === this.ticket?.team_id) || {};
    },
    // @tickets_cases P4 — etiqueta corta del vencimiento efectivo para el botón inline.
    dueLabel() {
      const iso = this.ticket?.effective_due_at;
      if (!iso) return this.$t('CASE_TICKETS.DUE_QUICK.NONE');
      return new Date(iso).toLocaleString(undefined, {
        day: '2-digit',
        month: '2-digit',
        hour: '2-digit',
        minute: '2-digit',
      });
    },
    // @tickets_cases P1 — "Tomar": disponible si el ticket no es ya mío y está abierto.
    canClaim() {
      const t = this.ticket;
      if (!t) return false;
      if (['closed', 'cancelled'].includes(t.status)) return false;
      return t.assignee_id !== this.currentUserID;
    },
    slaText() {
      const t = this.ticket;
      if (!t) return '';
      if (t.sla_status === 'overdue')
        return this.$t('CASE_TICKETS.SLA_OVERDUE');
      const target = t.first_response_at
        ? t.resolution_time_target
        : t.first_response_time_target;
      if (!target) return '—';
      const elapsed = (Date.now() - new Date(t.created_at).getTime()) / 60000;
      const remaining = Math.max(0, target - elapsed);
      const h = Math.floor(remaining / 60);
      const m = Math.floor(remaining % 60);
      return h > 0 ? `${h}h ${m}min` : `${m}min`;
    },
  },
  watch: {
    // Plan Actividad del caso (P3) — «tasks» y «meetings» son sub-pestañas de
    // Pendientes: se elige la sub-pestaña y se queda en 'pending' (así un
    // segundo «ir a tareas agendadas» vuelve a disparar).
    activeDetailTab(key) {
      if (key !== 'tasks' && key !== 'meetings') return;
      this.pendingView = key;
      this.activeDetailTab = 'pending';
    },
    // Plan-Plantilla-Tareas-Etapa — al cambiar de etapa nacen tareas nuevas.
    stageColumnId(now, before) {
      if (before !== undefined && now !== before) this.reloadTasks();
    },
    ticketId() {
      // Cambiar de ticket es abrir un ticket: vuelve a Actividad.
      this.activeDetailTab = 'activity';
      this.pendingView = 'tasks';
      this.descExpanded = false;
      this.loadTicket();
    },
    // @tickets_cases — cuando el ticket termina de cargar, si venimos de la
    // bandeja aplicamos la acción de notas pendiente (filtrar o componer).
    'ticket.description': function onDescription() {
      this.$nextTick(this.measureDescription);
    },
    ticket(val) {
      // Plan-Casos E1 — Lista/Tablero/Métricas del menú abren la clase de este caso.
      if (val) {
        rememberCaseClass(this.$route.params.accountId, caseClassOfTicket(val));
      }
      if (val && this.entryNote) {
        const payload = this.entryNote;
        this.entryNote = null;
        this.$nextTick(() => this.applyEntryNote(payload));
      }
      // @tickets_cases F2 — lo mismo para la entrada a Reuniones.
      if (val && this.entryMeeting) {
        const payload = this.entryMeeting;
        this.entryMeeting = null;
        this.$nextTick(() => this.applyEntryMeeting(payload));
      }
    },
  },
  // Asistente (Dali) — al confirmar algo del asistente, el caso se refresca.
  created() {
    this.$emitter.on('assistant:done', this.onAssistantDone);
    this.$emitter.on('taskReportsChanged', this.onReportsChanged);
  },
  mounted() {
    this.loadTicket();
    this.$store.dispatch('teams/get');
    this.$store.dispatch('agents/get');
    this.$store.dispatch('caseTickets/fetchSettings'); // modo simple/ITIL
    this.$store.dispatch('caseTickets/fetchTypes'); // F2b — tipos de orden de trabajo
    this.startPresence();
    this.$emitter.on('caseConflictResolved', this.onConflictResolved);
    this.applyEntryQuery();
    window.addEventListener('resize', this.measureDescription);
  },
  // La cabecera se dibuja después de cargar el caso: se vuelve a medir si la
  // descripción cabe (solo cambia el valor si cambió, sin ciclo de renders).
  updated() {
    this.measureDescription();
  },
  beforeDestroy() {
    this.stopPresence();
    this.$emitter.off('caseConflictResolved', this.onConflictResolved);
    window.removeEventListener('resize', this.measureDescription);
    this.$emitter.off('assistant:done', this.onAssistantDone);
    this.$emitter.off('taskReportsChanged', this.onReportsChanged);
  },
  methods: {
    // ¿La descripción no cabe en su renglón? (más ancha o con varios párrafos)
    measureDescription() {
      if (this.descExpanded) return;
      const el = this.$refs.descriptionText;
      const text = this.ticket?.description || '';
      const overflows =
        !!el && (el.scrollWidth > el.clientWidth || text.includes('\n'));
      if (overflows !== this.descOverflows) this.descOverflows = overflows;
    },
    // @tickets_cases — abre la ficha del contacto. Pide el contacto completo al
    // backend: el ticket solo trae nombre y correo, no el resto de sus datos.
    openContactPanel() {
      const id = this.ticket?.contact_id;
      // Solo de la organización (sin contacto): abre su ficha.
      if (!id && this.ticket?.organization_id) {
        this.$router.push({
          name: 'organization_detail',
          params: {
            accountId: this.$route.params.accountId,
            organizationId: this.ticket.organization_id,
          },
        });
        return;
      }
      if (!id) return;
      this.$store.dispatch('contacts/show', { id });
      this.showContactPanel = true;
    },
    closeContactPanel() {
      this.showContactPanel = false;
    },
    // K1 — presencia en lugar de bloqueo: nadie impide a nadie; se ve quién más está.
    // Si se cierra la pestaña sin salir, la señal caduca sola (90 s en el servidor).
    startPresence() {
      this.pingPresence();
      this.presenceTimer = setInterval(this.pingPresence, 30000);
    },
    stopPresence() {
      clearInterval(this.presenceTimer);
      this.presenceTimer = null;
      CaseTicketsAPI.presence(this.ticketId, true).catch(() => {});
    },
    async pingPresence() {
      try {
        const { data } = await CaseTicketsAPI.presence(this.ticketId);
        this.viewers = data.viewers || [];
      } catch {
        this.viewers = [];
      }
    },
    onConflictResolved(ticketId) {
      if (Number(ticketId) === Number(this.ticketId)) {
        this.$store.dispatch('caseTickets/fetchEvents', {
          ticketId: this.ticketId,
        });
      }
    },
    onDetailTabChange(index) {
      const tab = this.barTabs[index];
      if (!tab) return;
      this.activeDetailTab = tab.key;
    },
    // Plan Actividad del caso (P4) — la barra «Registrar» de la Actividad abre la
    // MISMA ventana de cada pestaña sin salir de la Actividad (las pestañas
    // ocultas siguen montadas; ver .case-tab-hidden). Mensaje: a Conversación.
    askAssistant(text) {
      toggleAssistant(true);
      this.$nextTick(() => this.$emitter.emit('assistant:ask', text));
    },
    onAssistantDone(proposal) {
      if (Number(proposal.payload?.case_id) !== Number(this.ticketId)) return;
      this.reloadEvents();
      this.activityTick += 1;
      this.reloadTasks();
      this.$refs.ticketMeetings?.load?.();
      this.$refs.ticketNotes?.load?.();
    },
    registerFromActivity(kind) {
      if (kind === 'message') {
        this.activeDetailTab = 'detail';
        // Listo para escribir: el cursor en la caja de respuesta del hilo.
        this.$nextTick(() =>
          this.$refs.ticketConversation?.$el?.querySelector('textarea')?.focus()
        );
        return;
      }
      const ref = {
        note: 'ticketNotes',
        task: 'ticketTasks',
        meeting: 'ticketMeetings',
      }[kind];
      this.$refs[ref]?.openCreate();
    },
    async copyFolio() {
      try {
        await navigator.clipboard.writeText(this.ticket.folio);
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.DETAIL.FOLIO_COPIED'),
        });
      } catch (_e) {
        // Sin portapapeles (http): no pasa nada, el folio se ve igual.
      }
    },
    selectMoreTab(key) {
      this.activeDetailTab = key;
      this.showMoreTabs = false;
    },
    // Plan Actividad del caso — un clic en la Actividad lleva a su pestaña.
    openDetailTab(key) {
      const target = TAB_ALIASES[key] || key;
      if (this.detailTabs.some(t => t.key === target)) {
        this.activeDetailTab = key;
      }
    },
    // Se ligó (o creó) la conversación: se vuelve a pedir el caso para pintar el
    // hilo, y los eventos para la línea de tiempo.
    onConversationLinked() {
      this.$store.dispatch('caseTickets/fetchTicket', this.ticketId);
      this.$store.dispatch('caseTickets/fetchEvents', {
        ticketId: this.ticketId,
      });
    },
    loadTicket() {
      // Siempre: el renglón de la lista no trae todo (p. ej. si se puede reabrir).
      this.$store.dispatch('caseTickets/fetchTicket', this.ticketId);
      this.$store.dispatch('caseTickets/fetchEvents', {
        ticketId: this.ticketId,
      });
      this.$store.dispatch('caseTickets/fetchRelations', this.ticketId);
    },
    // @tickets_cases — el Avance lee los mismos case_events que las notas, así
    // que al crear/editar/borrar una nota hay que repintarlo.
    reloadEvents() {
      this.$store.dispatch('caseTickets/fetchEvents', {
        ticketId: this.ticketId,
      });
    },
    // Tareas, Tareas agendadas y Notas son listas aparte: lo que cambia en una se
    // cuenta en las otras (notas de la tarea, sus agendadas, el reporte que entra
    // como nota). Se recargan como al confirmar algo de Dali.
    onInvestigated() {
      this.$refs.ticketNotes?.load?.();
      this.onNotesChanged();
    },
    onNotesChanged() {
      this.reloadEvents();
      this.reloadTasks();
    },
    // Las dos listas de tareas del caso: las normales y las que se repiten.
    reloadTasks() {
      this.$refs.ticketTasks?.load?.();
      this.$refs.ticketRecurring?.load?.();
    },
    onTasksSaved() {
      this.refetch();
      this.activityTick += 1;
      this.$refs.ticketNotes?.load?.();
    },
    // «Reportar avance» (ventana de arriba): si fue de este caso, su contador de
    // reportes y la Actividad.
    onReportsChanged(info) {
      if (!info || Number(info.caseId) !== Number(this.ticketId)) return;
      this.reloadEvents();
      this.activityTick += 1;
      this.reloadTasks();
    },
    onMeetingsChanged() {
      this.reloadEvents();
      this.reloadTasks();
      this.$refs.ticketNotes?.load?.();
    },
    // @tickets_cases — clic afuera (v-on-clickaway): cada bloque cierra solo lo suyo. Si
    // uno cerrara todos, el clic en el botón del otro apagaría su menú al abrirlo.
    // Un solo clickaway para las dos barras de la cabecera (fix de develop, #133).
    closeActionMenus() {
      this.closeTransitionMenu();
      this.closeDueMenu();
    },
    closeDueMenu() {
      this.showDueMenu = false;
    },
    closeTransitionMenu() {
      this.showTransitionMenu = false;
    },
    // @tickets_cases — entrada del dropdown de estado. Un salto de columna
    // (viaColumnMove) va directo por el endpoint `move` — el backend decide el
    // estado destino, igual que el Kanban. El resto sigue el flujo de siempre:
    // recuerda a qué columna apunta la opción elegida y dispara la transición.
    selectTransition(opt) {
      if (opt.viaColumnMove) {
        this.moveToColumn(opt.columnId);
        return;
      }
      this.pendingColumnId = opt.columnId || null;
      this.transitionTo(opt.status);
    },
    // @tickets_cases — salto de columna independiente del status (ver
    // validTransitions). Si el backend responde `requires_closure`, abre el modal
    // de cierre ya existente y recuerda la columna destino para completarlo desde
    // confirmClose.
    async moveToColumn(columnId) {
      this.showTransitionMenu = false;
      // Cancelar por columna cierra directo. Cerrada y las de oportunidad pasan antes por
      // su modal (requires_closure / requires_outcome) y preguntan ahí.
      const column = this.typeColumns.find(c => c.id === columnId);
      const cancels =
        !this.isCommercial && (column?.statuses || []).includes('cancelled');
      const decision = cancels ? await this.askPendingTasks('cancelled') : {};
      if (decision === null) return;
      try {
        await this.$store.dispatch('caseTickets/moveTicketColumn', {
          ticketId: this.ticketId,
          caseTypeColumnId: columnId,
          ...decision,
        });
        this.refetch();
      } catch (e) {
        // Plan-Clase-Comercial F4 — el embudo pide resultado o fecha.
        if (e.response?.data?.requires_outcome) {
          this.openOutcome(e.response.data.outcome || null, columnId);
          return;
        }
        if (e.response?.data?.requires_postpone) {
          this.openPostpone(columnId);
          return;
        }
        if (e.response?.data?.requires_closure) {
          this.closeViaColumnMoveId = columnId;
          this.closeForm = this.emptyCloseForm();
          this.showCloseModal = true;
          return;
        }
        this.$emitter.emit('newToastMessage', {
          message: e.response?.data?.error || 'No se pudo mover el caso',
        });
      }
    },
    async transitionTo(status) {
      this.showTransitionMenu = false;
      // 2G — cerrar exige documentar el cierre (modal obligatorio).
      if (status === 'closed') {
        this.closeForm = this.emptyCloseForm();
        this.closeViaColumnMoveId = null; // este cierre es un status directo, no un salto de columna
        this.showCloseModal = true;
        return;
      }
      // 2F — resolver un problema con incidentes vinculados pregunta si propagar.
      if (
        status === 'resolved' &&
        this.isProblem &&
        this.relatedIncidentsCount
      ) {
        this.propagateToIncidents = true;
        this.showResolveProblemModal = true;
        return;
      }
      // @tickets_cases — bitácora Fase 2: popup de motivo opcional al cambiar
      // estado (osTicket). El motivo ya viaja hasta transition! y se muestra
      // como "Motivo" en el Recorrido; aquí solo se captura.
      this.pendingStatus = status;
      this.transitionReason = '';
      await this.loadOrphanMeetings(status);
      this.showReasonModal = true;
      this.$nextTick(() => this.$refs.reasonInput?.focus());
    },
    // @tickets_cases — confirma el cambio de estado con el motivo opcional.
    async confirmTransition() {
      const status = this.pendingStatus;
      if (!status) return;
      const reason = this.transitionReason.trim();
      this.showReasonModal = false;
      const extra = reason ? { reason } : {};
      // F5 — solo se cancela si el agente lo aceptó, con las citas a la vista.
      if (this.orphanMeetings.length && this.cancelOrphanMeetings) {
        extra.cancel_meetings = true;
      }
      await this.runTransition(status, extra);
      this.pendingStatus = null;
      this.transitionReason = '';
      this.orphanMeetings = [];
    },
    // F5 — reuniones futuras que quedarían huérfanas con este cambio de estado.
    // El backend devuelve también el default de la casilla para ese destino.
    async loadOrphanMeetings(status) {
      this.orphanMeetings = [];
      this.cancelOrphanMeetings = false;
      // Al cerrar o cancelar las pregunta la ventana de lo pendiente, junto con las tareas.
      if (['closed', 'cancelled'].includes(status)) return;
      try {
        const { data } = await CaseMeetingsAPI.upcoming(this.ticketId, {
          target_status: status,
        });
        this.orphanMeetings = data.case_meetings || [];
        this.cancelOrphanMeetings = !!data.cancel_default;
      } catch (e) {
        this.orphanMeetings = [];
      }
    },
    // @tickets_cases — cierra el modal de cierre sin aplicar nada; limpia también
    // el rastro de un salto de columna pendiente (si el modal se abrió por ahí).
    cancelCloseModal() {
      this.showCloseModal = false;
      this.closeViaColumnMoveId = null;
    },
    // Formulario de cierre vacío; una orden arranca con sus horas reales si ya
    // estaban capturadas.
    emptyCloseForm() {
      return {
        closure_type: 'resolved',
        closure_cause: '',
        closure_solution: '',
        customer_confirmed: false,
        actual_hours: this.ticket?.actual_hours ?? '',
        received_by: '',
        conformity_note: '',
      };
    },
    closurePayload() {
      const f = this.closeForm;
      if (this.isProject) {
        return {
          closure_solution: String(f.closure_solution || '').trim(),
        };
      }
      if (this.isWorkOrder) {
        return {
          actual_hours: f.actual_hours,
          received_by: String(f.received_by).trim(),
          conformity_note: String(f.conformity_note).trim() || undefined,
        };
      }
      return {
        closure_type: f.closure_type,
        closure_cause: f.closure_cause.trim(),
        closure_solution: f.closure_solution.trim(),
        customer_confirmed: f.customer_confirmed,
      };
    },
    // @tickets_cases 2G — confirmar cierre documentado
    async confirmClose() {
      if (!this.closeFormValid) return;
      const closure = this.closurePayload();
      // @tickets_cases — el modal se abrió por un salto de columna (moveToColumn),
      // no por el dropdown de 13 estados: completa el movimiento por columna con
      // los datos de cierre en vez de transicionar directo a 'closed'.
      if (this.closeViaColumnMoveId) {
        const decision = await this.askPendingTasks('closed');
        if (decision === null) return;
        const columnId = this.closeViaColumnMoveId;
        this.closeViaColumnMoveId = null;
        this.showCloseModal = false;
        try {
          await this.$store.dispatch('caseTickets/moveTicketColumn', {
            ticketId: this.ticketId,
            caseTypeColumnId: columnId,
            closure,
            ...decision,
          });
          this.refetch();
        } catch (e) {
          this.$emitter.emit('newToastMessage', {
            message: e.response?.data?.error || 'No se pudo mover el caso',
          });
        }
        return;
      }
      // Con «Volver» sigue abierta la ventana de cierre, con lo que ya escribió.
      if ((await this.runTransition('closed', { closure })) === false) return;
      this.showCloseModal = false;
    },
    closureTypeLabel(t) {
      return this.$t(`CASE_TICKETS.CLOSURE.TYPES.${t}`) || t;
    },
    // @tickets_cases 3B — aplicar / descartar la sugerencia de clasificación de IA
    async applyAiSuggestion() {
      try {
        await this.$store.dispatch('caseTickets/applyAiSuggestion', {
          ticketId: this.ticketId,
        });
        this.$store.dispatch('caseTickets/fetchEvents', {
          ticketId: this.ticketId,
        });
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.AI.SUGGESTION.APPLIED'),
        });
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.AI.SUGGESTION.ERROR'),
        });
      }
    },
    async dismissAiSuggestion() {
      try {
        await this.$store.dispatch(
          'caseTickets/dismissAiSuggestion',
          this.ticketId
        );
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.AI.SUGGESTION.ERROR'),
        });
      }
    },
    // @tickets_cases 3C — generar respuesta sugerida desde la KB
    async generateReply() {
      this.isSuggestingReply = true;
      this.replyCopied = false;
      try {
        this.replySuggestion = await this.$store.dispatch(
          'caseTickets/suggestReply',
          this.ticketId
        );
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.AI.REPLY.ERROR'),
        });
      } finally {
        this.isSuggestingReply = false;
      }
    },
    async copyReply() {
      if (!this.replySuggestion?.reply) return;
      try {
        await navigator.clipboard.writeText(this.replySuggestion.reply);
        this.replyCopied = true;
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.AI.REPLY.COPIED'),
        });
      } catch (e) {
        this.replyCopied = false;
      }
    },
    // @tickets_cases P2 — lleva la sugerencia de la IA a la caja de respuesta del
    // hilo (cambia al Resumen, donde ahora vive la conversación, y precarga el texto).
    useReplyInConversation() {
      const text = this.replySuggestion?.reply;
      if (!text) return;
      this.activeDetailTab = 'detail';
      this.$nextTick(() => this.$refs.ticketConversation?.setReply(text));
    },
    // @tickets_cases 3E — generar resumen + causa raíz
    async generateSummary() {
      this.isSummarizing = true;
      try {
        this.summaryResult = await this.$store.dispatch(
          'caseTickets/summarizeTicket',
          this.ticketId
        );
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.AI.SUMMARY.ERROR'),
        });
      } finally {
        this.isSummarizing = false;
      }
    },
    // @tickets_cases 3D — detección de incidentes repetidos
    async detectDuplicates() {
      this.isDetectingDuplicates = true;
      try {
        this.duplicateResult = await this.$store.dispatch(
          'caseTickets/detectDuplicates',
          this.ticketId
        );
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.AI.DUPLICATE.ERROR'),
        });
      } finally {
        this.isDetectingDuplicates = false;
      }
    },
    // Vincula un match como duplicado (reusa las relaciones 2E).
    async linkDuplicate(match) {
      this.linkingDuplicateId = match.id;
      try {
        await this.$store.dispatch('caseTickets/createRelation', {
          ticketId: this.ticketId,
          relatedTicketId: match.id,
          relationType: 'duplicate',
        });
        // quita el match ya vinculado de la lista
        this.duplicateResult = {
          ...this.duplicateResult,
          matches: this.duplicateResult.matches.filter(m => m.id !== match.id),
        };
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.AI.DUPLICATE.LINKED'),
        });
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.AI.DUPLICATE.ERROR'),
        });
      } finally {
        this.linkingDuplicateId = null;
      }
    },
    goToTicket(id) {
      this.$router.push({
        name: 'gestorTickets_detail',
        params: { id },
      });
    },
    // @tickets_cases 3F — generar seguimiento sugerido
    async generateFollowUp() {
      this.isFollowingUp = true;
      this.followUpCopied = false;
      try {
        this.followUpResult = await this.$store.dispatch(
          'caseTickets/followUp',
          this.ticketId
        );
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.AI.FOLLOWUP.ERROR'),
        });
      } finally {
        this.isFollowingUp = false;
      }
    },
    async copyFollowUp() {
      if (!this.followUpMessage) return;
      try {
        await navigator.clipboard.writeText(this.followUpMessage);
        this.followUpCopied = true;
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.AI.FOLLOWUP.COPIED'),
        });
      } catch (e) {
        this.followUpCopied = false;
      }
    },
    // @tickets_cases 3E — prellena el modal de cierre con causa raíz + solución de la IA
    async suggestCloseWithAi() {
      this.isSummarizing = true;
      try {
        const res = await this.$store.dispatch(
          'caseTickets/summarizeTicket',
          this.ticketId
        );
        if (res?.root_cause) this.closeForm.closure_cause = res.root_cause;
        if (res?.suggested_solution) {
          this.closeForm.closure_solution = res.suggested_solution;
        }
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.AI.SUMMARY.ERROR'),
        });
      } finally {
        this.isSummarizing = false;
      }
    },
    // @tickets_cases 2H — base de conocimiento
    buildArticleContent() {
      const t = this.ticket || {};
      const parts = [];
      if (t.description) parts.push(`## Síntoma\n\n${t.description}`);
      if (t.closure_cause) parts.push(`## Causa\n\n${t.closure_cause}`);
      if (t.closure_solution)
        parts.push(`## Solución\n\n${t.closure_solution}`);
      return parts.join('\n\n');
    },
    async openArticleModal() {
      this.kbPortals = await this.$store.dispatch('caseTickets/fetchKbPortals');
      this.articleForm = {
        portal_id: this.kbPortals[0]?.id || '',
        category_id: '',
        title: this.ticket?.title || '',
        content: this.buildArticleContent(),
        published: false,
      };
      this.showArticleModal = true;
    },
    async confirmGenerateArticle() {
      if (!this.articleForm.portal_id) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.KB.NO_PORTAL'),
        });
        return;
      }
      this.isGeneratingArticle = true;
      try {
        await this.$store.dispatch('caseTickets/generateArticle', {
          ticketId: this.ticketId,
          portal_id: this.articleForm.portal_id,
          category_id: this.articleForm.category_id || undefined,
          title: this.articleForm.title.trim() || undefined,
          content: this.articleForm.content.trim() || undefined,
          published: this.articleForm.published,
        });
        this.showArticleModal = false;
        this.refetch();
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.KB.SUCCESS'),
        });
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: e.response?.data?.error || this.$t('CASE_TICKETS.KB.ERROR'),
        });
      } finally {
        this.isGeneratingArticle = false;
      }
    },
    articleStatusLabel(status) {
      return this.$t(`CASE_TICKETS.KB.STATUS.${status}`) || status;
    },
    // ¿Qué pasa con lo pendiente? Solo al cerrar o cancelar, que bloquean el caso.
    // Devuelve { pending_tasks, cancel_meetings }; null = se regresó y no se cierra.
    async askPendingTasks(status) {
      // Una ventana a la vez: la de motivo o cierre se esconde sin perder lo escrito.
      this.askingPendingTasks = true;
      try {
        return await this.$refs.tasksOnClose.ask(this.ticketId, status);
      } finally {
        this.askingPendingTasks = false;
      }
    },
    async runTransition(status, extra = {}) {
      if (['closed', 'cancelled'].includes(status)) {
        const decision = await this.askPendingTasks(status);
        if (decision === null) {
          this.pendingColumnId = null;
          return false;
        }
        extra = { ...extra, ...decision };
      }
      const columnId = this.pendingColumnId;
      this.pendingColumnId = null;
      try {
        await this.$store.dispatch('caseTickets/transitionTicket', {
          ticketId: this.ticketId,
          contactId: this.ticket?.contact_id,
          status,
          ...extra,
        });
        // Tras transitar, transition! ya corrió resync_type_column (el puntero
        // se limpia si la columna anterior no cubre el nuevo estado). Si la
        // opción elegida venía de una columna del tipo y esa columna SÍ cubre
        // el estado alcanzado, fijamos el puntero — solo mueve el puntero
        // (move_within_state en el backend), nunca dispara otra transición.
        const column =
          columnId && this.typeColumns.find(c => c.id === columnId);
        if (column && (column.statuses || []).includes(status)) {
          try {
            await this.$store.dispatch('caseTickets/moveTicketColumn', {
              ticketId: this.ticketId,
              caseTypeColumnId: columnId,
            });
          } catch (e) {
            // No bloqueante: el estado ya cambió; el tablero cae al fallback
            // por status si el puntero no queda fijado.
          }
        }
        this.refetch();
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: e.response?.data?.error || 'No se pudo cambiar el estado',
        });
      }
      return true;
    },
    // ── Plan-Clase-Comercial F4 — oportunidades ──
    async openOutcome(outcome = null, columnId = null) {
      this.outcomePreset = outcome;
      this.outcomeColumnId = columnId;
      // Plan-Catalogo-Cotizaciones — con varias cotizaciones vivas, el modal
      // pregunta cuál aceptó el cliente si se gana.
      this.outcomeQuotes = [];
      try {
        const { data } = await QuotesAPI.list({
          opportunity_id: this.ticketId,
          status: 'open',
        });
        this.outcomeQuotes = data.quotes || [];
      } catch {
        this.outcomeQuotes = [];
      }
      this.showOutcomeModal = true;
    },
    async confirmOutcome(payload) {
      const columnId = this.outcomeColumnId;
      const decision = await this.askPendingTasks('closed');
      if (decision === null) return;
      try {
        if (columnId) {
          await this.$store.dispatch('caseTickets/moveTicketColumn', {
            ticketId: this.ticketId,
            caseTypeColumnId: columnId,
            closure: payload,
            ...decision,
          });
        } else {
          await this.$store.dispatch('caseTickets/closeWithOutcome', {
            ticketId: this.ticketId,
            ...payload,
            ...decision,
          });
        }
        this.showOutcomeModal = false;
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.COMMERCIAL.OUTCOME_MODAL.SUCCESS', {
            outcome: this.$t(
              `CASE_TICKETS.COMMERCIAL.OUTCOMES.${payload.outcome}`
            ),
          }),
        });
        this.refetch();
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message:
            e.response?.data?.error ||
            this.$t('CASE_TICKETS.COMMERCIAL.OUTCOME_MODAL.ERROR'),
          type: 'error',
        });
      }
    },
    openPostpone(columnId = null) {
      this.postponeColumnId = columnId;
      this.showPostponeModal = true;
    },
    async confirmPostpone({
      postponed_until: postponedUntil,
      postpone_reason_id: postponeReasonId,
      reason,
    }) {
      const columnId = this.postponeColumnId;
      try {
        if (columnId) {
          await this.$store.dispatch('caseTickets/moveTicketColumn', {
            ticketId: this.ticketId,
            caseTypeColumnId: columnId,
            postponedUntil,
            postponeReasonId,
            reason,
          });
        } else {
          await this.$store.dispatch('caseTickets/postponeTicket', {
            ticketId: this.ticketId,
            postponed_until: postponedUntil,
            postpone_reason_id: postponeReasonId,
            reason,
          });
        }
        this.showPostponeModal = false;
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.COMMERCIAL.POSTPONE_MODAL.SUCCESS'),
        });
        this.refetch();
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message:
            e.response?.data?.error ||
            this.$t('CASE_TICKETS.COMMERCIAL.POSTPONE_MODAL.ERROR'),
          type: 'error',
        });
      }
    },
    async resumeOpportunity() {
      try {
        await this.$store.dispatch('caseTickets/resumeTicket', {
          ticketId: this.ticketId,
        });
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.COMMERCIAL.RESUMED'),
        });
        this.refetch();
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message:
            e.response?.data?.error ||
            this.$t('CASE_TICKETS.COMMERCIAL.RESUME_ERROR'),
          type: 'error',
        });
      }
    },
    refetch() {
      this.$store.dispatch('caseTickets/fetchTicket', this.ticketId);
      this.$store.dispatch('caseTickets/fetchEvents', {
        ticketId: this.ticketId,
      });
    },
    // @tickets_cases 2F — Problema / Cambio
    openDetailsModal() {
      const a = this.changeAttrs;
      this.detailsForm = this.isProblem
        ? { workaround: a.workaround || '', root_cause: a.root_cause || '' }
        : {
            risk_level: a.risk_level || 'medium',
            requires_approval: !!a.requires_approval,
            rollback_plan: a.rollback_plan || '',
            scheduled_window: a.scheduled_window || '',
          };
      this.showDetailsModal = true;
    },
    async saveDetails() {
      this.isSavingDetails = true;
      try {
        await this.$store.dispatch('caseTickets/updateTicketDetails', {
          ticketId: this.ticketId,
          details: { ...this.detailsForm },
        });
        this.showDetailsModal = false;
      } finally {
        this.isSavingDetails = false;
      }
    },
    async approveChange() {
      try {
        await this.$store.dispatch('caseTickets/changeApproval', {
          ticketId: this.ticketId,
          status: 'approved',
        });
        this.refetch();
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.CHANGE.APPROVED_TOAST'),
        });
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message:
            e.response?.data?.error || this.$t('CASE_TICKETS.CHANGE.ERROR'),
        });
      }
    },
    openRejectModal() {
      this.rejectReason = '';
      this.showRejectModal = true;
    },
    async confirmRejectChange() {
      try {
        await this.$store.dispatch('caseTickets/changeApproval', {
          ticketId: this.ticketId,
          status: 'rejected',
          reason: this.rejectReason.trim() || undefined,
        });
        this.showRejectModal = false;
        this.refetch();
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.CHANGE.REJECTED_TOAST'),
        });
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message:
            e.response?.data?.error || this.$t('CASE_TICKETS.CHANGE.ERROR'),
        });
      }
    },
    async confirmResolveProblem() {
      this.showResolveProblemModal = false;
      await this.runTransition('resolved', {
        propagateToIncidents: this.propagateToIncidents,
      });
      this.$store.dispatch('caseTickets/fetchRelations', this.ticketId);
    },
    riskLabel(level) {
      return this.$t(`CASE_TICKETS.CHANGE.RISK.${level}`) || level;
    },
    approvalLabel(status) {
      return this.$t(`CASE_TICKETS.CHANGE.APPROVAL.${status}`) || status;
    },
    approvalBadge(status) {
      return (
        {
          pending:
            'bg-yellow-100 text-yellow-800 dark:bg-yellow-900 dark:text-yellow-300',
          approved:
            'bg-green-100 text-green-800 dark:bg-green-900 dark:text-green-300',
          rejected: 'bg-red-100 text-red-800 dark:bg-red-900 dark:text-red-300',
        }[status] || 'bg-slate-100 text-slate-700'
      );
    },
    // @tickets_cases P1 — cambio de prioridad inline (acción rápida estilo osTicket).
    async setPriority(priority) {
      this.showPriorityMenu = false;
      if (priority === this.ticket?.priority) return;
      try {
        await this.$store.dispatch('caseTickets/updatePriority', {
          ticketId: this.ticketId,
          contactId: this.ticket?.contact_id,
          priority,
        });
        this.refetch();
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.PRIORITY_QUICK.SUCCESS'),
        });
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message:
            e.response?.data?.error ||
            this.$t('CASE_TICKETS.PRIORITY_QUICK.ERROR'),
        });
      }
    },
    // @tickets_cases P4 — vencimiento inline (osTicket "Due Date").
    openDueMenu() {
      this.showPriorityMenu = false;
      this.showTransitionMenu = false;
      // Precarga el input con la fecha efectiva (manual o estimada por SLA), en hora local.
      this.dueDraft = this.toDatetimeLocal(this.ticket?.effective_due_at);
      this.showDueMenu = !this.showDueMenu;
    },
    async saveDueAt() {
      // El input datetime-local da hora local → la mandamos en ISO (UTC) al backend.
      const dueAt = this.dueDraft
        ? new Date(this.dueDraft).toISOString()
        : null;
      await this.persistDueAt(dueAt);
    },
    async clearDueAt() {
      await this.persistDueAt(null);
    },
    async persistDueAt(dueAt) {
      this.showDueMenu = false;
      try {
        await this.$store.dispatch('caseTickets/updateDueAt', {
          ticketId: this.ticketId,
          contactId: this.ticket?.contact_id,
          dueAt,
        });
        this.refetch();
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.DUE_QUICK.SUCCESS'),
        });
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message:
            e.response?.data?.error || this.$t('CASE_TICKETS.DUE_QUICK.ERROR'),
        });
      }
    },
    // Convierte un ISO a valor de input datetime-local (YYYY-MM-DDTHH:mm) en hora local.
    toDatetimeLocal(iso) {
      if (!iso) return '';
      const d = new Date(iso);
      const pad = n => String(n).padStart(2, '0');
      return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(
        d.getDate()
      )}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
    },
    // @tickets_cases P1 — "Tomar": autoasignar el ticket al agente actual (1 clic).
    claimTicket() {
      this.assign({ assigneeId: this.currentUserID });
    },
    // @tickets_cases Fase A — asignación manual (agente y equipo coexisten).
    // @tickets_cases — selección desde el MultiselectDropdown (id 0 = Ninguno).
    onSelectAgent(item) {
      this.assign({ assigneeId: item && item.id ? item.id : null });
    },
    onSelectTeam(item) {
      this.assign({ teamId: item && item.id ? item.id : null });
    },
    async assign(payload) {
      try {
        await this.$store.dispatch('caseTickets/assignTicket', {
          ticketId: this.ticketId,
          contactId: this.ticket?.contact_id,
          ...payload,
        });
        // Refresca el ticket del detalle (getTicketById lee de ticketsList) y su timeline.
        this.$store.dispatch('caseTickets/fetchTicket', this.ticketId);
        this.$store.dispatch('caseTickets/fetchEvents', {
          ticketId: this.ticketId,
        });
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.ASSIGN.SUCCESS'),
        });
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message:
            e.response?.data?.error || this.$t('CASE_TICKETS.ASSIGN.ERROR'),
        });
      }
    },
    // @tickets_cases 2D — escalamiento por niveles
    openEscalate() {
      this.escalateForm = { team_id: '', reason: '' };
      this.showEscalateModal = true;
    },
    async confirmEscalate() {
      try {
        await this.$store.dispatch('caseTickets/escalateTicket', {
          ticketId: this.ticketId,
          contactId: this.ticket?.contact_id,
          teamId: this.escalateForm.team_id || undefined,
          reason: this.escalateForm.reason.trim() || undefined,
        });
        this.showEscalateModal = false;
        this.$store.dispatch('caseTickets/fetchTicket', this.ticketId);
        this.$store.dispatch('caseTickets/fetchEvents', {
          ticketId: this.ticketId,
        });
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.ESCALATION.SUCCESS'),
        });
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message:
            e.response?.data?.error || this.$t('CASE_TICKETS.ESCALATION.ERROR'),
        });
      }
    },
    // @tickets_cases — reapertura: el motivo es obligatorio, así que el modal
    // no deja guardar vacío y el backend vuelve a validarlo.
    // @tickets_cases — tras editar, refrescar la ficha y el timeline (el cambio
    // de prioridad/tipo puede haber emitido eventos).
    onTicketEdited() {
      this.showEditModal = false;
      this.refetch();
    },
    onClientAssigned() {
      this.showAssignClient = false;
      this.$emitter.emit('newToastMessage', {
        message: this.$t('CASE_TICKETS.ASSIGN_CLIENT.DONE'),
      });
      this.refetch();
    },
    openReopenModal() {
      this.reopenReason = '';
      this.showReopenModal = true;
      this.$nextTick(() => this.$refs.reopenInput?.focus());
    },
    async confirmReopen() {
      const reason = this.reopenReason.trim();
      if (!reason) return;
      this.isReopening = true;
      try {
        await this.$store.dispatch('caseTickets/reopenTicket', {
          ticketId: this.ticketId,
          contactId: this.ticket?.contact_id,
          reason,
        });
        this.showReopenModal = false;
        this.reopenReason = '';
        // Igual que runTransition: la ficha se repinta desde el servidor.
        this.refetch();
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.REOPEN.SUCCESS'),
        });
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message:
            e.response?.data?.error || this.$t('CASE_TICKETS.REOPEN.ERROR'),
        });
      } finally {
        this.isReopening = false;
      }
    },
    // @tickets_cases — el botón del encabezado abre EL MISMO modal que la
    // pestaña Notas. Antes tenía modal y endpoint propios, así que una nota
    // creada desde aquí no refrescaba la tabla de Notas.
    openNoteModal() {
      this.activeDetailTab = 'notes';
      this.$nextTick(() => this.$refs.ticketNotes?.openCreate());
    },
    // @tickets_cases — "agregar nota" desde una fila de la tabla de tareas: salta
    // a la pestaña Notas y abre el modal ya atado a esa tarea (folio T00N).
    openNoteForTask(task) {
      this.activeDetailTab = 'notes';
      this.$nextTick(() => this.$refs.ticketNotes?.openCreate(task));
    },
    // @tickets_cases — "ver notas" desde la columna de conteo de una tarea: salta
    // a la pestaña Notas ya filtrada por el folio de esa tarea.
    openNotesForTask(task) {
      this.activeDetailTab = 'notes';
      this.$nextTick(() => this.$refs.ticketNotes?.showTaskNotes(task));
    },
    // @tickets_cases F2 — "agregar reunión" desde una fila de la tabla de tareas:
    // salta a la pestaña Reuniones y abre el modal ya atado a esa tarea.
    // Tareas agendadas › «Ver la tarea»: va a Tareas y la abre.
    openTaskFromMeeting(task) {
      const recurring = this.$refs.ticketRecurring?.tasks?.some(
        t => t.id === task.id
      );
      this.activeDetailTab = 'tasks';
      this.$nextTick(() => {
        if (recurring) this.pendingView = 'recurring';
        const list = recurring ? 'ticketRecurring' : 'ticketTasks';
        this.$refs[list]?.openTaskById(task.id);
      });
    },
    openMeetingForTask(task) {
      this.activeDetailTab = 'meetings';
      this.$nextTick(() => this.$refs.ticketMeetings?.openCreate(task));
    },
    // @tickets_cases F2 — "ver reuniones" de una tarea: salta a la pestaña ya
    // filtrada por el folio de esa tarea.
    openMeetingsForTask(task) {
      this.activeDetailTab = 'meetings';
      this.$nextTick(() => this.$refs.ticketMeetings?.showTaskMeetings(task));
    },
    // @tickets_cases — al entrar con ?tab=notes&task=N (desde la bandeja de
    // tareas): abre Notas; compose=1 abre el modal de alta atado a la tarea, si
    // no filtra por su folio. Si el ticket ya está cargado actúa ya; si no, deja
    // la acción pendiente para el watcher `ticket`.
    applyEntryQuery() {
      const q = this.$route.query || {};
      // @tickets_cases F2 — mismo contrato que Notas, pero para Reuniones.
      if (q.tab === 'meetings') {
        this.applyEntryMeetings(q);
        return;
      }
      // «Mi resumen» abre el caso directo en su pestaña Tareas; al volver de
      // una cotización se regresa a la pestaña Cotizaciones.
      if (q.tab === 'tasks' || q.tab === 'quotes') {
        this.activeDetailTab = q.tab;
        return;
      }
      if (q.tab !== 'notes') return;
      this.activeDetailTab = 'notes';
      const seq = Number(q.task);
      if (!seq) return;
      const payload = {
        seq,
        taskId: Number(q.taskId) || null,
        compose: q.compose === '1',
      };
      if (this.ticket) this.$nextTick(() => this.applyEntryNote(payload));
      else this.entryNote = payload;
    },
    // @tickets_cases F2 — ?tab=meetings&task=N[&taskId=&compose=1]
    applyEntryMeetings(q) {
      this.activeDetailTab = 'meetings';
      const seq = Number(q.task);
      if (!seq) return;
      const payload = {
        seq,
        taskId: Number(q.taskId) || null,
        compose: q.compose === '1',
      };
      if (this.ticket) this.$nextTick(() => this.applyEntryMeeting(payload));
      else this.entryMeeting = payload;
    },
    applyEntryMeeting({ seq, taskId, compose }) {
      const meetings = this.$refs.ticketMeetings;
      if (!meetings) return;
      if (compose && taskId) {
        meetings.openCreate({ id: taskId, sequence: seq, title: '' });
      } else {
        meetings.showTaskMeetings({ sequence: seq });
      }
    },
    applyEntryNote({ seq, taskId, compose }) {
      const notes = this.$refs.ticketNotes;
      if (!notes) return;
      if (compose && taskId) {
        notes.openCreate({ id: taskId, sequence: seq, title: '' });
      } else {
        notes.showTaskNotes({ sequence: seq });
      }
    },
    // @tickets_cases 2E — relaciones entre tickets
    openRelationModal() {
      this.relationForm = { relation_type: 'duplicate' };
      this.relationQuery = '';
      this.relationResults = [];
      this.relationSelected = null;
      this.showRelationModal = true;
    },
    onRelationSearch() {
      clearTimeout(this.relationSearchTimer);
      const q = this.relationQuery.trim();
      this.relationSelected = null;
      if (q.length < 2) {
        this.relationResults = [];
        return;
      }
      this.relationSearchTimer = setTimeout(async () => {
        this.isSearchingTickets = true;
        try {
          const results = await this.$store.dispatch(
            'caseTickets/searchTickets',
            { q }
          );
          this.relationResults = results.filter(t => t.id !== this.ticketId);
        } finally {
          this.isSearchingTickets = false;
        }
      }, 300);
    },
    selectRelationResult(t) {
      this.relationSelected = t;
      this.relationResults = [];
      this.relationQuery = `${t.folio || t.title}`;
    },
    async confirmRelation() {
      if (!this.relationSelected) return;
      try {
        await this.$store.dispatch('caseTickets/createRelation', {
          ticketId: this.ticketId,
          relatedTicketId: this.relationSelected.id,
          relationType: this.relationForm.relation_type,
        });
        this.showRelationModal = false;
        this.$store.dispatch('caseTickets/fetchEvents', {
          ticketId: this.ticketId,
        });
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.RELATIONS.SUCCESS'),
        });
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message:
            e.response?.data?.error || this.$t('CASE_TICKETS.RELATIONS.ERROR'),
        });
      }
    },
    openDeleteRelation(relation) {
      this.relationToDelete = relation;
      this.showDeleteRelation = true;
    },
    async confirmDeleteRelation() {
      try {
        await this.$store.dispatch('caseTickets/deleteRelation', {
          ticketId: this.ticketId,
          relationId: this.relationToDelete.id,
        });
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.RELATIONS.REMOVE_SUCCESS'),
        });
      } finally {
        this.showDeleteRelation = false;
        this.relationToDelete = null;
      }
    },
    relationLabel(relation) {
      return this.$t(
        `CASE_TICKETS.RELATION_TYPES.${relation.relation_type}.${relation.direction}`
      );
    },
    relationTypeLabel(type) {
      return this.$t(`CASE_TICKETS.RELATION_TYPES.${type}.outgoing`);
    },
    // Plan-Clase-Orden-de-Trabajo F2b — abre el alta de reunión ya precargada
    // con la orden (visitDefaults), en la pestaña Reuniones.
    scheduleVisit() {
      this.activeDetailTab = 'meetings';
      this.$nextTick(() => this.$refs.ticketMeetings?.openCreate());
    },
    openWorkOrderModal(target = 'work_order') {
      this.fromCaseTarget = target;
      this.workOrderTypeId = this.fromCaseTypes[0]?.id || '';
      this.showWorkOrderModal = true;
    },
    async createWorkOrder() {
      if (!this.workOrderTypeId || this.isCreatingWorkOrder) return;
      this.isCreatingWorkOrder = true;
      try {
        const create =
          this.fromCaseTarget === 'project'
            ? CaseTicketsAPI.createProject
            : CaseTicketsAPI.createWorkOrder;
        const { data } = await create.call(
          CaseTicketsAPI,
          this.ticketId,
          this.workOrderTypeId
        );
        const order = data.case_ticket;
        this.showWorkOrderModal = false;
        this.$emitter.emit('newToastMessage', {
          message: this.$t(`${this.fromCaseBase}.SUCCESS`, {
            folio: order.folio || `#${order.id}`,
          }),
        });
        this.openRelatedTicket(order.id);
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message:
            e.response?.data?.error || this.$t(`${this.fromCaseBase}.ERROR`),
          type: 'error',
        });
      } finally {
        this.isCreatingWorkOrder = false;
      }
    },
    // Agregar o quitar un caso del proyecto cambia su avance y sus relaciones.
    onProjectChildrenChanged() {
      this.refetch();
      this.$store.dispatch('caseTickets/fetchRelations', this.ticketId);
    },
    openRelatedTicket(id) {
      this.$router.push({
        name: 'gestorTickets_detail',
        params: { id: String(id) },
      });
    },
    priorityBadge(p) {
      return (
        {
          low: 'bg-slate-100 text-slate-700 dark:bg-slate-700 dark:text-slate-300',
          medium:
            'bg-blue-100 text-blue-800 dark:bg-blue-900 dark:text-blue-300',
          high: 'bg-yellow-100 text-yellow-800 dark:bg-yellow-900 dark:text-yellow-300',
          urgent: 'bg-red-100 text-red-800 dark:bg-red-900 dark:text-red-300',
        }[p] || 'bg-slate-100 text-slate-700'
      );
    },
    // @tickets_cases — esquema de color del botón "Prioridad" según la prioridad.
    priorityScheme(p) {
      return (
        {
          low: 'secondary',
          medium: 'primary',
          high: 'warning',
          urgent: 'alert',
        }[p] || 'secondary'
      );
    },
    // @tickets_cases P1 — punto de color por prioridad (para el dropdown rápido).
    priorityDot(p) {
      return (
        {
          low: 'bg-slate-400',
          medium: 'bg-blue-500',
          high: 'bg-yellow-500',
          urgent: 'bg-red-500',
        }[p] || 'bg-slate-400'
      );
    },
    slaBadge(sla) {
      return (
        {
          on_time:
            'bg-green-100 text-green-800 dark:bg-green-900 dark:text-green-300',
          at_risk:
            'bg-yellow-100 text-yellow-800 dark:bg-yellow-900 dark:text-yellow-300',
          overdue: 'bg-red-100 text-red-800 dark:bg-red-900 dark:text-red-300',
        }[sla] ||
        'bg-green-100 text-green-800 dark:bg-green-900 dark:text-green-300'
      );
    },
    slaInfoColor(sla) {
      return (
        {
          on_time: 'text-slate-700 dark:text-slate-200',
          at_risk: 'text-yellow-600 dark:text-yellow-400',
          overdue: 'text-red-600 dark:text-red-400',
        }[sla] || 'text-slate-700 dark:text-slate-200'
      );
    },
    statusLabel(key) {
      return this.$t(`CASE_TICKETS.STATUSES.${key}`) || key;
    },
    // Modo simple: colapsa el estado ITIL a su etiqueta simple para mostrar.
    displayStatus(status) {
      return this.itilEnabled ? status : toSimpleStatus(status);
    },
    priorityLabel(key) {
      return this.$t(`CASE_TICKETS.PRIORITIES.${key}`) || key;
    },
    // @tickets_cases — etiqueta del canal/origen del ticket
    originLabel(key) {
      return this.$t(`CASE_TICKETS.ORIGINS.${key}`) || key || '—';
    },
    formatDate(d) {
      if (!d) return '';
      return new Date(d).toLocaleString(undefined, {
        day: '2-digit',
        month: '2-digit',
        year: 'numeric',
        hour: '2-digit',
        minute: '2-digit',
      });
    },
  },
};
</script>

<template>
  <div
    class="relative flex flex-col flex-1 w-full h-full overflow-hidden bg-slate-25 dark:bg-slate-900"
  >
    <!-- Header -->
    <div
      class="flex flex-col flex-shrink-0 gap-2 px-6 py-4 bg-white border-b dark:bg-slate-900 border-slate-50 dark:border-slate-800/50"
    >
      <div class="flex flex-wrap items-center gap-2">
        <woot-button
          size="small"
          variant="clear"
          color-scheme="secondary"
          icon="chevron-left"
          @click="$router.push(backRoute)"
        >
          {{ backLabel }}
        </woot-button>
        <!-- Caso dentro de un proyecto: se ve de dónde viene y se vuelve a él. -->
        <button
          v-if="parentProject"
          type="button"
          class="flex items-center min-w-0 gap-1 px-2 py-1 text-xs font-medium border rounded-full text-indigo-700 border-indigo-200 bg-indigo-50 hover:bg-indigo-100 dark:text-indigo-300 dark:border-indigo-800 dark:bg-indigo-900/30 dark:hover:bg-indigo-900/50"
          :title="$t('CASE_TICKETS.DETAIL.BACK_TO_PROJECT')"
          @click="openRelatedTicket(parentProject.id)"
        >
          <fluent-icon icon="briefcase" size="12" />
          <span>{{ $t('CASE_TICKETS.DETAIL.PARENT_PROJECT') }}</span>
          <span v-if="parentProject.folio" class="font-mono">
            {{ `#${parentProject.folio}` }}
          </span>
          <span class="max-w-xs font-normal truncate">
            {{ `· ${parentProject.title}` }}
          </span>
        </button>
        <!-- Plan Actividad del caso — folio, tipo, estado, SLA y nivel en el
             renglón de «Volver»: se consultan, pero no es lo primero que se lee. -->
        <template v-if="ticket">
          <button
            v-if="ticket.folio"
            type="button"
            class="p-0 font-mono text-xs font-semibold tracking-wider bg-transparent border-0 cursor-pointer text-slate-500 dark:text-slate-400 hover:text-woot-600"
            :title="$t('CASE_TICKETS.DETAIL.COPY_FOLIO')"
            @click="copyFolio"
          >
            {{ ticket.folio }}
          </button>
          <span
            v-if="ticket.case_type"
            class="px-1.5 py-0.5 text-[11px] font-medium uppercase tracking-wide rounded text-white"
            :style="{ backgroundColor: ticket.case_type.color }"
            ><span class="font-normal opacity-75">{{
              $t('CASE_TICKETS.DETAIL.TYPE_LABEL')
            }}</span>
            {{ ticket.case_type.name }}</span
          >
          <span
            class="px-1.5 py-0.5 text-[11px] font-medium uppercase tracking-wide rounded bg-slate-100 text-slate-800 dark:bg-slate-700 dark:text-slate-300"
            ><span class="font-normal opacity-75">{{
              $t('CASE_TICKETS.DETAIL.STATUS_LABEL')
            }}</span>
            {{ statusLabel(displayStatus(ticket.status)) }}</span
          >
          <!-- Prioridad no va aquí: ya se ve (con color) en el botón "Prioridad". -->
          <span
            v-if="hasSla"
            class="px-1.5 py-0.5 text-[11px] font-medium uppercase tracking-wide rounded"
            :class="slaBadge(ticket.sla_status)"
            >{{
              ticket.sla_status === 'overdue' ? slaText : 'SLA: ' + slaText
            }}</span
          >
          <span
            v-if="hasSla"
            class="px-1.5 py-0.5 text-[11px] font-medium uppercase tracking-wide rounded bg-purple-100 text-purple-800 dark:bg-purple-900 dark:text-purple-300"
            :title="$t('CASE_TICKETS.ESCALATION.LEVEL_TITLE')"
            ><span class="font-normal opacity-75">{{
              $t('CASE_TICKETS.DETAIL.LEVEL_LABEL')
            }}</span>
            {{ escalationLabel }}</span
          >
          <!-- Asistente (Dali) D3 — delegado a un agente IA; un clic pregunta cómo va -->
          <button
            v-if="ticket.delegation"
            type="button"
            class="flex items-center gap-1 px-1.5 py-0.5 text-[11px] font-medium rounded bg-violet-100 text-violet-800 dark:bg-violet-900/40 dark:text-violet-200 hover:bg-violet-200"
            :title="ticket.delegation.objective"
            @click="askAssistant($t('ASSISTANT.ASK_TRACKING'))"
          >
            <fluent-icon icon="bot" size="12" />
            {{
              $t('ASSISTANT.DELEGATED', {
                agent: ticket.delegation.agent || '—',
                status: $t(
                  `ASSISTANT.TRACKING_STATUS.${ticket.delegation.status}`
                ),
              })
            }}
          </button>
        </template>
      </div>

      <div v-if="ticket" class="flex items-start justify-between gap-4">
        <div class="flex flex-col gap-1 min-w-0">
          <!-- Plan Actividad del caso — primero QUIÉN: la organización (si hay) y el
               contacto; un clic abre su ficha. Interno sin contacto: el solicitante. -->
          <!-- «Uso interno» pegado al nombre, en el mismo renglón (antes quedaba sola y centrada abajo). -->
          <div
            v-if="headerOrganization || contactDisplayName"
            class="flex items-center min-w-0 gap-2"
          >
            <button
              type="button"
              class="flex items-baseline min-w-0 gap-1.5 p-0 text-left bg-transparent border-0 cursor-pointer hover:underline"
              :title="$t('CASE_TICKETS.CONTACT_PANEL.OPEN')"
              @click="openContactPanel"
            >
              <span
                v-if="headerOrganization"
                class="text-lg font-semibold truncate text-slate-800 dark:text-slate-100"
              >
                {{ headerOrganization }}
              </span>
              <span
                v-if="contactDisplayName"
                class="truncate"
                :class="
                  headerOrganization
                    ? 'text-base text-slate-500 dark:text-slate-400'
                    : 'text-lg font-semibold text-slate-800 dark:text-slate-100'
                "
              >
                <template v-if="headerOrganization">· </template
                >{{ contactDisplayName }}
              </span>
            </button>
            <InternalUseTag v-if="internalOrg" class="flex-shrink-0" />
            <!-- Caso de la organización sin contacto: ligarle con quién se trata -->
            <woot-button
              v-if="!ticket.contact_id && !ticket.is_internal"
              size="tiny"
              variant="smooth"
              color-scheme="primary"
              icon="person-add"
              class="flex-shrink-0"
              @click="showAssignClient = true"
            >
              {{ $t('CASE_TICKETS.ASSIGN_CLIENT.CONTACT_BUTTON') }}
            </woot-button>
          </div>
          <span
            v-else-if="ticket.is_internal"
            class="text-lg font-semibold text-slate-800 dark:text-slate-100"
          >
            {{ $t('CASE_TICKETS.DETAIL.INTERNAL_CASE')
            }}<template v-if="ticket.requester">
              · {{ ticket.requester.name }}</template
            >
            <!-- «Ligar a un cliente»: deja de ser interno (también cerrado: es corregir de quién es). -->
            <woot-button
              size="tiny"
              variant="smooth"
              color-scheme="primary"
              icon="person-add"
              class="ml-1 align-middle"
              @click="showAssignClient = true"
            >
              {{ $t('CASE_TICKETS.ASSIGN_CLIENT.BUTTON') }}
            </woot-button>
          </span>
          <!-- @tickets_cases — título a UNA sola línea con "…": envolver a dos
               líneas empujaba las pestañas y descuadraba la cabecera. Completo
               en el tooltip y al abrir "Editar ticket". -->
          <div class="flex items-center min-w-0 gap-1">
            <h2
              class="m-0 text-xl font-bold truncate text-slate-800 dark:text-slate-100"
              :title="ticket.title"
            >
              {{ ticket.title }}
            </h2>
            <!-- Editar caso: junto a lo que edita (título y descripción). Cerrado = solo lectura. -->
            <woot-button
              v-if="!isFrozen"
              size="tiny"
              variant="clear"
              color-scheme="secondary"
              icon="edit"
              class="flex-shrink-0"
              :title="$t('CASE_TICKETS.EDIT.BUTTON')"
              @click="showEditModal = true"
            />
          </div>
          <!-- @tickets_cases — descripción a UNA sola línea con "…" para no
               empujar las pestañas. Si no cabe, «Ver todo» la despliega a todo
               lo ancho debajo de la cabecera (con sus saltos de línea y un alto
               máximo con scroll) y «Ver menos» la regresa. Leer se puede
               siempre, también cerrado; editar es solo el lápiz. -->
          <div
            v-if="ticket.description"
            class="flex items-baseline min-w-0 gap-1.5"
          >
            <p
              v-show="!descExpanded"
              ref="descriptionText"
              class="m-0 text-sm truncate text-slate-600 dark:text-slate-300"
            >
              {{ ticket.description }}
            </p>
            <button
              v-if="descOverflows"
              type="button"
              class="flex-shrink-0 p-0 text-xs font-medium text-woot-600 dark:text-woot-300 hover:underline"
              @click="descExpanded = !descExpanded"
            >
              {{
                descExpanded
                  ? $t('CASE_TICKETS.DETAIL.VIEW_LESS')
                  : $t('CASE_TICKETS.DETAIL.VIEW_FULL')
              }}
            </button>
          </div>
        </div>

        <!-- @tickets_cases — columna derecha: acciones arriba + fechas debajo.
             UN solo clickaway para las dos barras: con uno en cada barra, el clic
             que abre un menú de una caía "fuera" de la otra y lo cerraba al
             instante (el menú «Cambiar estado» nunca se veía). -->
        <div
          v-on-clickaway="closeActionMenus"
          class="flex flex-col items-end flex-shrink-0 gap-3"
        >
          <!-- Acciones (barra accionable inline — estilo osTicket) -->
          <div class="relative flex flex-wrap items-center justify-end gap-2">
            <!-- Plan-Clase-Comercial F4 — cerrar con resultado / posponer -->
            <template v-if="isCommercial && !isFrozen">
              <woot-button
                size="small"
                variant="smooth"
                color-scheme="success"
                icon="checkmark-circle"
                @click="openOutcome('won')"
              >
                {{ $t('CASE_TICKETS.COMMERCIAL.ACTIONS.WON') }}
              </woot-button>
              <woot-button
                size="small"
                variant="smooth"
                color-scheme="alert"
                icon="dismiss-circle"
                @click="openOutcome('lost')"
              >
                {{ $t('CASE_TICKETS.COMMERCIAL.ACTIONS.LOST') }}
              </woot-button>
            </template>

            <!-- Plan-Clase-Orden-de-Trabajo F2b — orden nueva desde este caso -->
            <woot-button
              v-if="canCreateWorkOrder"
              size="small"
              variant="smooth"
              color-scheme="secondary"
              icon="briefcase"
              @click="openWorkOrderModal('work_order')"
            >
              {{ $t('CASE_TICKETS.WORK_ORDER.FROM_CASE.BUTTON') }}
            </woot-button>
            <!-- Plan-Clase-Proyecto P2 — proyecto nuevo desde una oportunidad ganada -->
            <woot-button
              v-if="canCreateProject"
              size="small"
              variant="smooth"
              color-scheme="secondary"
              icon="briefcase"
              @click="openWorkOrderModal('project')"
            >
              {{ $t('CASE_TICKETS.PROJECT.FROM_CASE.BUTTON') }}
            </woot-button>

            <!-- @tickets_cases — Reabrir: solo si el backend lo autoriza -->
            <woot-button
              v-if="canReopen"
              size="small"
              variant="smooth"
              color-scheme="alert"
              icon="arrow-rotate-counter-clockwise"
              @click="openReopenModal"
            >
              {{ $t('CASE_TICKETS.REOPEN.BUTTON') }}
            </woot-button>

            <woot-button
              v-if="canEscalate"
              size="small"
              variant="smooth"
              color-scheme="warning"
              icon="arrow-trending-lines"
              @click="openEscalate"
            >
              {{ $t('CASE_TICKETS.ESCALATION.BUTTON') }}
            </woot-button>
            <!-- Cerrado o cancelado no cambia de estado: se reabre con su botón.
                 En una oportunidad, Ganada y Perdida quedan a la vista y el menú
                 suma Posponer/Retomar y Cancelar. -->
            <CaseStatusMenu
              v-if="!isFrozen"
              :options="validTransitions"
              :current-label="currentStage.label"
              :is-commercial="isCommercial"
              :is-postponed="!!ticket.is_postponed"
              :is-loading="isTransitioning"
              @select="selectTransition"
              @cancel="openOutcome('cancelled')"
              @postpone="openPostpone"
              @resume="resumeOpportunity"
            />
          </div>
          <!-- Fechas + asignación: siempre visibles, son parte de la ficha del
               ticket (no dependen de la pestaña). 'Vence' no va aquí: ya está en
               el botón de vencimiento. -->
          <div class="flex flex-col items-end gap-3">
            <!-- Vence, a la altura de Equipo y Responsable (Vincular caso está en su pestaña) -->
            <div class="flex flex-wrap items-end justify-end gap-2">
              <div class="flex items-center gap-2 pb-0.5">
                <!-- @tickets_cases P4 — Vencimiento inline (osTicket "Due Date") -->
                <div class="relative">
                  <woot-button
                    size="small"
                    variant="smooth"
                    :color-scheme="ticket.due_overdue ? 'alert' : 'secondary'"
                    icon="calendar-clock"
                    :disabled="isFrozen"
                    :title="
                      isFrozen ? $t('CASE_TICKETS.REOPEN.FROZEN_HINT') : ''
                    "
                    @click="openDueMenu"
                  >
                    {{ $t('CASE_TICKETS.DUE_QUICK.LABEL') }}: {{ dueLabel }}
                  </woot-button>
                  <div
                    v-if="showDueMenu"
                    class="absolute right-0 z-50 p-3 mt-1 bg-white border rounded-md shadow-md dark:bg-slate-800 border-slate-100 dark:border-slate-700 min-w-[240px]"
                  >
                    <input
                      v-model="dueDraft"
                      type="datetime-local"
                      class="w-full mb-2 text-sm"
                    />
                    <div class="flex items-center justify-between gap-2">
                      <button
                        type="button"
                        class="text-xs text-red-600 hover:underline dark:text-red-400 disabled:opacity-40"
                        :disabled="!ticket.due_at"
                        @click="clearDueAt"
                      >
                        {{ $t('CASE_TICKETS.DUE_QUICK.CLEAR') }}
                      </button>
                      <woot-button
                        size="tiny"
                        color-scheme="primary"
                        @click="saveDueAt"
                      >
                        {{ $t('CASE_TICKETS.DUE_QUICK.SAVE') }}
                      </woot-button>
                    </div>
                    <p
                      class="mt-2 mb-0 text-[11px] text-slate-400 dark:text-slate-500"
                    >
                      {{ $t('CASE_TICKETS.DUE_QUICK.HINT') }}
                    </p>
                  </div>
                </div>
              </div>
              <!-- Asignación con el dropdown nativo de Chatwoot (avatar + buscador) -->
              <div
                class="grid w-[28rem] max-w-full grid-cols-2 gap-x-4 gap-y-1"
              >
                <div class="flex flex-col gap-1 text-left">
                  <label
                    class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
                    >{{ $t('CASE_TICKETS.ASSIGN.TEAM_LABEL') }}</label
                  >
                  <MultiselectDropdown
                    :options="teamsList"
                    :selected-item="assignedTeamItem"
                    :has-thumbnail="false"
                    :multiselector-title="$t('CASE_TICKETS.ASSIGN.TEAM_LABEL')"
                    :multiselector-placeholder="$t('CASE_TICKETS.ASSIGN.NONE')"
                    :no-search-result="
                      $t('AGENT_MGMT.MULTI_SELECTOR.SEARCH.NO_RESULTS.TEAM')
                    "
                    :input-placeholder="
                      $t('AGENT_MGMT.MULTI_SELECTOR.SEARCH.PLACEHOLDER.INPUT')
                    "
                    @click="onSelectTeam"
                  />
                </div>
                <div class="flex flex-col gap-1 text-left">
                  <label
                    class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
                    >{{ $t('CASE_TICKETS.ASSIGN.AGENT_LABEL') }}</label
                  >
                  <MultiselectDropdown
                    :options="agentsList"
                    :selected-item="assignedAgentItem"
                    :multiselector-title="$t('CASE_TICKETS.ASSIGN.AGENT_LABEL')"
                    :multiselector-placeholder="$t('CASE_TICKETS.ASSIGN.NONE')"
                    :no-search-result="
                      $t('AGENT_MGMT.MULTI_SELECTOR.SEARCH.NO_RESULTS.AGENT')
                    "
                    :input-placeholder="
                      $t('AGENT_MGMT.MULTI_SELECTOR.SEARCH.PLACEHOLDER.AGENT')
                    "
                    @click="onSelectAgent"
                  />
                </div>
              </div>
            </div>
            <!-- El solicitante de un caso interno ya va arriba, en «Caso interno · nombre». -->
          </div>
        </div>
      </div>
      <p
        v-if="ticket && ticket.description && descExpanded"
        class="w-full p-3 m-0 mt-2 overflow-y-auto text-sm break-words rounded-md max-h-60 bg-slate-25 dark:bg-slate-800 text-slate-700 dark:text-slate-200"
      >
        <span class="whitespace-pre-line">{{ ticket.description }}</span>
      </p>
    </div>

    <!-- Plan-Clase-Comercial F4 — franja «Datos comerciales» -->
    <CommercialPanel
      v-if="ticket && isCommercial"
      :ticket="ticket"
      @updated="refetch"
      @editPostpone="openPostpone()"
    />

    <!-- Pestañas del detalle (pinneadas, no scrollean) -->
    <!-- K1 — presencia: quién más tiene abierto este caso (no bloquea nada) -->
    <div
      v-if="ticket && viewers.length"
      class="flex items-center gap-2 px-6 py-2 text-sm flex-shrink-0 bg-woot-50 text-woot-800 border-b border-woot-100 dark:bg-woot-900/30 dark:text-woot-200 dark:border-woot-900/50"
    >
      <fluent-icon icon="people" size="16" />
      <span>{{
        $tc('CASE_TICKETS.PRESENCE.BANNER', viewers.length, {
          names: viewerNames,
        })
      }}</span>
    </div>

    <div
      v-if="ticket"
      class="flex-shrink-0 px-6 bg-white border-b dark:bg-slate-900 border-slate-50 dark:border-slate-800/50"
    >
      <div class="flex flex-wrap items-center gap-2">
        <woot-tabs :index="barTabIndex" @change="onDetailTabChange">
          <woot-tabs-item
            v-for="(t, i) in barTabs"
            :key="t.key"
            :index="i"
            :name="t.label"
            :count="t.count || 0"
            :show-badge="!!t.count"
          />
        </woot-tabs>
        <!-- Plan Actividad del caso (P3) — el resto de las pestañas -->
        <div
          v-if="moreTabs.length"
          v-on-clickaway="() => (showMoreTabs = false)"
          class="relative"
        >
          <woot-button
            size="small"
            variant="clear"
            color-scheme="secondary"
            @click="showMoreTabs = !showMoreTabs"
          >
            {{ $t('CASE_TICKETS.DETAIL_TABS.MORE') }}
            <fluent-icon icon="chevron-down" size="12" class="ml-1" />
          </woot-button>
          <ul
            v-if="showMoreTabs"
            class="absolute left-0 z-50 py-1 mt-1 list-none bg-white border rounded-md shadow-md top-full dark:bg-slate-800 border-slate-100 dark:border-slate-700 min-w-[200px]"
          >
            <li
              v-for="t in moreTabs"
              :key="t.key"
              class="flex items-center justify-between gap-3 px-4 py-2 text-sm cursor-pointer text-slate-600 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-700"
              :class="
                t.key === currentTabKey
                  ? 'font-medium text-woot-600 dark:text-woot-300'
                  : ''
              "
              @click="selectMoreTab(t.key)"
            >
              <span>{{ t.label }}</span>
              <span v-if="t.count" class="text-xs text-slate-400">
                {{ t.count }}
              </span>
            </li>
          </ul>
        </div>
        <!-- Plan Actividad del caso — conversaciones del caso y «registrar», a la
             altura de las pestañas (siempre visibles): la historia gana espacio.
             Abren la ventana de su pestaña sin salir de la que estás. -->
        <div class="flex flex-wrap items-center gap-2 py-1 ml-auto">
          <CaseConversationsMenu
            v-if="ticket.contact_id"
            :ticket="ticket"
            :refresh-key="`${ticket.updated_at}-${events.length}`"
            @openTab="openDetailTab"
            @linked="onConversationLinked"
          />
          <span
            v-if="ticket.contact_id"
            class="w-px h-5 bg-slate-200 dark:bg-slate-700"
          />
          <CaseInvestigateButton
            v-if="investigateEnabled && !isFrozen"
            :ticket-id="ticket.id"
            @done="onInvestigated"
          />
          <woot-button
            v-for="action in registerActions"
            :key="action.kind"
            size="small"
            variant="smooth"
            color-scheme="secondary"
            :icon="action.icon"
            @click="registerFromActivity(action.kind)"
          >
            {{ $t(`CASE_TICKETS.ACTIVITY.REGISTER_ACTIONS.${action.kind}`) }}
          </woot-button>
        </div>
      </div>
    </div>

    <!-- Loading -->
    <div
      v-if="!ticket && isFetchingList"
      class="flex items-center justify-center flex-1 text-slate-400 dark:text-slate-500"
    >
      <span>{{ $t('CASE_TICKETS.DETAIL.LOADING') }}</span>
    </div>

    <div
      v-else-if="ticket"
      class="flex flex-col flex-1 gap-6 p-6 overflow-y-auto"
    >
      <!-- Plan-Plantilla-Tareas-Etapa T3 — listo para pasar a la siguiente etapa -->
      <StageAdvanceBanner
        v-if="stageAdvance"
        :advance="stageAdvance"
        @advance="moveToColumn"
      />
      <!-- F1.2 — lo que le queda al cliente de su póliza -->
      <PolicyBalanceBanner
        v-if="ticket.policy_balances"
        :balances="ticket.policy_balances"
      />
      <!-- Soporte: confirmar una falla nuestra y avisar que ya quedó -->
      <CaseFaultPanel
        v-if="ticket.metadata && ticket.metadata.support_fault"
        v-show="['activity', 'detail'].includes(currentTabKey)"
        :ticket-id="ticket.id"
        @changed="onInvestigated"
      />
      <!-- @tickets_cases — ligar conversación, programar mensaje y delegar a agente IA -->
      <CaseConversationActions
        v-show="currentTabKey === 'detail'"
        :ticket="ticket"
        @linked="onConversationLinked"
      />
      <!-- ════ Pestaña Resumen (P2): conversación al frente + sidebar de datos ════ -->
      <div
        v-show="currentTabKey === 'detail'"
        class="flex flex-col gap-6 xl:flex-row xl:items-start"
      >
        <!-- Hilo de conversación (protagonista, sticky en pantallas anchas) -->
        <div
          v-if="ticket.conversation_display_id"
          class="xl:flex-1 xl:min-w-0 xl:sticky xl:top-0"
        >
          <div class="h-[60vh] xl:h-[calc(100vh-21rem)]">
            <TicketConversation
              ref="ticketConversation"
              :key="ticket.conversation_display_id"
              :conversation-id="ticket.conversation_display_id"
              class="h-full"
            />
          </div>
        </div>

        <!-- Sidebar: datos del ticket (toma todo el ancho si no hay conversación) -->
        <div
          class="flex flex-col min-w-0 gap-6"
          :class="
            ticket.conversation_display_id
              ? 'xl:w-[400px] xl:flex-shrink-0'
              : 'flex-1'
          "
        >
          <!-- Sugerencia de clasificación IA (3B, modo suggest) -->
          <div
            v-if="aiSuggestion"
            class="p-4 border rounded-lg bg-violet-50 border-violet-200 dark:bg-violet-900/20 dark:border-violet-800"
          >
            <div class="flex items-start justify-between gap-3 mb-3">
              <div class="flex items-center gap-2">
                <fluent-icon
                  icon="wand"
                  size="18"
                  class="text-violet-600 dark:text-violet-300"
                />
                <span
                  class="text-sm font-semibold text-violet-800 dark:text-violet-200"
                  >{{ $t('CASE_TICKETS.AI.SUGGESTION.TITLE') }}</span
                >
                <span
                  v-if="aiConfidencePct !== null"
                  class="px-1.5 py-0.5 text-[10px] font-medium rounded-full bg-violet-100 text-violet-700 dark:bg-violet-800 dark:text-violet-100"
                  >{{
                    $t('CASE_TICKETS.AI.SUGGESTION.CONFIDENCE', {
                      pct: aiConfidencePct,
                    })
                  }}</span
                >
              </div>
            </div>
            <div class="grid grid-cols-2 gap-x-4 gap-y-2 mb-3">
              <div
                v-for="row in aiSuggestionRows"
                :key="row.label"
                class="flex flex-col gap-0.5"
              >
                <span
                  class="text-xs tracking-wide uppercase text-violet-400 dark:text-violet-500"
                  >{{ row.label }}</span
                >
                <span
                  class="text-sm font-medium text-violet-800 dark:text-violet-100"
                  >{{ row.value }}</span
                >
              </div>
            </div>
            <p
              v-if="aiSuggestion.reasoning"
              class="m-0 mb-3 text-xs italic text-violet-600 dark:text-violet-300"
            >
              {{ aiSuggestion.reasoning }}
            </p>
            <div class="flex justify-end gap-2">
              <woot-button
                size="small"
                variant="clear"
                color-scheme="secondary"
                @click="dismissAiSuggestion"
              >
                {{ $t('CASE_TICKETS.AI.SUGGESTION.DISMISS') }}
              </woot-button>
              <woot-button
                size="small"
                icon="checkmark"
                @click="applyAiSuggestion"
              >
                {{ $t('CASE_TICKETS.AI.SUGGESTION.APPLY') }}
              </woot-button>
            </div>
          </div>

          <!-- Campos personalizados (2K) -->
          <div
            v-if="customFieldRows.length"
            v-show="currentTabKey === 'detail'"
            class="p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
          >
            <h3
              class="mb-4 text-base font-semibold text-slate-800 dark:text-slate-100"
            >
              {{ $t('CASE_TICKETS.CUSTOM_FIELDS.DETAIL_TITLE') }}
            </h3>
            <div class="grid grid-cols-2 gap-4">
              <div
                v-for="row in customFieldRows"
                :key="row.key"
                class="flex flex-col gap-0.5"
              >
                <span
                  class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
                  >{{ row.label }}</span
                >
                <span
                  class="text-sm font-medium text-slate-700 dark:text-slate-200"
                  >{{ row.value }}</span
                >
              </div>
            </div>
          </div>

          <!-- Cierre documentado (2G). Una oportunidad muestra su resultado en la
               franja comercial y una orden su conformidad en su franja, no
               causa/solución. -->
          <div
            v-if="isClosed && !isCommercial && !isWorkOrder && !isProject"
            v-show="currentTabKey === 'detail'"
            class="p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
          >
            <h3
              class="mb-4 text-base font-semibold text-slate-800 dark:text-slate-100"
            >
              {{ $t('CASE_TICKETS.CLOSURE.TITLE') }}
            </h3>
            <div class="grid grid-cols-2 gap-4">
              <div class="flex flex-col gap-0.5">
                <span
                  class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
                  >{{ $t('CASE_TICKETS.CLOSURE.TYPE') }}</span
                >
                <span
                  class="text-sm font-medium text-slate-700 dark:text-slate-200"
                  >{{
                    ticket.closure_type
                      ? closureTypeLabel(ticket.closure_type)
                      : '—'
                  }}</span
                >
              </div>
              <div class="flex flex-col gap-0.5">
                <span
                  class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
                  >{{ $t('CASE_TICKETS.CLOSURE.CUSTOMER_CONFIRMED') }}</span
                >
                <span
                  class="text-sm font-medium text-slate-700 dark:text-slate-200"
                  >{{
                    ticket.customer_confirmed
                      ? $t('CASE_TICKETS.CLOSURE.YES')
                      : $t('CASE_TICKETS.CLOSURE.NO')
                  }}</span
                >
              </div>
              <div class="flex flex-col col-span-2 gap-0.5">
                <span
                  class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
                  >{{ $t('CASE_TICKETS.CLOSURE.CAUSE') }}</span
                >
                <span class="text-sm text-slate-700 dark:text-slate-200">{{
                  ticket.closure_cause || '—'
                }}</span>
              </div>
              <div class="flex flex-col col-span-2 gap-0.5">
                <span
                  class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
                  >{{ $t('CASE_TICKETS.CLOSURE.SOLUTION') }}</span
                >
                <span class="text-sm text-slate-700 dark:text-slate-200">{{
                  ticket.closure_solution || '—'
                }}</span>
              </div>
            </div>

            <!-- 2H — artículo de base de conocimiento -->
            <div
              class="flex items-center justify-between pt-4 mt-4 border-t border-slate-75 dark:border-slate-700"
            >
              <div
                v-if="ticket.kb_article"
                class="flex items-center min-w-0 gap-2 text-sm"
              >
                <fluent-icon icon="book" size="16" class="text-woot-500" />
                <span
                  class="font-medium text-slate-700 dark:text-slate-200 truncate"
                  >{{ ticket.kb_article.title }}</span
                >
                <span
                  class="px-1.5 py-0.5 text-[11px] uppercase rounded bg-slate-100 text-slate-600 dark:bg-slate-700 dark:text-slate-300"
                  >{{ articleStatusLabel(ticket.kb_article.status) }}</span
                >
              </div>
              <span v-else class="text-sm text-slate-400 dark:text-slate-500">{{
                $t('CASE_TICKETS.KB.NONE')
              }}</span>
              <woot-button
                v-if="!ticket.kb_article"
                size="tiny"
                variant="smooth"
                color-scheme="secondary"
                icon="book"
                @click="openArticleModal"
              >
                {{ $t('CASE_TICKETS.KB.GENERATE') }}
              </woot-button>
            </div>
          </div>

          <!-- Detalles de Problema (2F) -->
          <div
            v-if="isProblem"
            v-show="currentTabKey === 'detail'"
            class="p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
          >
            <div class="flex items-center justify-between mb-4">
              <h3
                class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
              >
                {{ $t('CASE_TICKETS.PROBLEM.TITLE') }}
              </h3>
              <woot-button
                size="tiny"
                variant="smooth"
                color-scheme="secondary"
                icon="edit"
                @click="openDetailsModal"
              >
                {{ $t('CASE_TICKETS.PROBLEM.EDIT') }}
              </woot-button>
            </div>
            <div class="grid grid-cols-1 gap-4">
              <div class="flex flex-col gap-0.5">
                <span
                  class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
                  >{{ $t('CASE_TICKETS.PROBLEM.ROOT_CAUSE') }}</span
                >
                <span class="text-sm text-slate-700 dark:text-slate-200">{{
                  changeAttrs.root_cause || '—'
                }}</span>
              </div>
              <div class="flex flex-col gap-0.5">
                <span
                  class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
                  >{{ $t('CASE_TICKETS.PROBLEM.WORKAROUND') }}</span
                >
                <span class="text-sm text-slate-700 dark:text-slate-200">{{
                  changeAttrs.workaround || '—'
                }}</span>
              </div>
            </div>
          </div>

          <!-- Detalles de Cambio (2F) -->
          <div
            v-if="isChange"
            v-show="currentTabKey === 'detail'"
            class="p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
          >
            <div class="flex items-center justify-between mb-4">
              <h3
                class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
              >
                {{ $t('CASE_TICKETS.CHANGE.TITLE') }}
              </h3>
              <div class="flex gap-2">
                <woot-button
                  v-if="changeApprovalStatus !== 'approved'"
                  size="tiny"
                  variant="smooth"
                  color-scheme="success"
                  icon="checkmark"
                  @click="approveChange"
                >
                  {{ $t('CASE_TICKETS.CHANGE.APPROVE') }}
                </woot-button>
                <woot-button
                  v-if="changeApprovalStatus !== 'rejected'"
                  size="tiny"
                  variant="smooth"
                  color-scheme="alert"
                  icon="dismiss"
                  @click="openRejectModal"
                >
                  {{ $t('CASE_TICKETS.CHANGE.REJECT') }}
                </woot-button>
                <woot-button
                  size="tiny"
                  variant="smooth"
                  color-scheme="secondary"
                  icon="edit"
                  @click="openDetailsModal"
                >
                  {{ $t('CASE_TICKETS.CHANGE.EDIT') }}
                </woot-button>
              </div>
            </div>
            <div class="grid grid-cols-2 gap-4">
              <div class="flex flex-col gap-0.5">
                <span
                  class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
                  >{{ $t('CASE_TICKETS.CHANGE.APPROVAL_STATUS') }}</span
                >
                <span
                  class="self-start px-1.5 py-0.5 text-[11px] font-medium uppercase tracking-wide rounded"
                  :class="approvalBadge(changeApprovalStatus)"
                  >{{ approvalLabel(changeApprovalStatus) }}</span
                >
              </div>
              <div class="flex flex-col gap-0.5">
                <span
                  class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
                  >{{ $t('CASE_TICKETS.CHANGE.RISK_LEVEL') }}</span
                >
                <span
                  class="text-sm font-medium text-slate-700 dark:text-slate-200"
                  >{{
                    changeAttrs.risk_level
                      ? riskLabel(changeAttrs.risk_level)
                      : '—'
                  }}</span
                >
              </div>
              <div class="flex flex-col gap-0.5">
                <span
                  class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
                  >{{ $t('CASE_TICKETS.CHANGE.SCHEDULED_WINDOW') }}</span
                >
                <span class="text-sm text-slate-700 dark:text-slate-200">{{
                  changeAttrs.scheduled_window || '—'
                }}</span>
              </div>
              <div class="flex flex-col gap-0.5">
                <span
                  class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
                  >{{ $t('CASE_TICKETS.CHANGE.REQUIRES_APPROVAL') }}</span
                >
                <span class="text-sm text-slate-700 dark:text-slate-200">{{
                  changeAttrs.requires_approval
                    ? $t('CASE_TICKETS.CHANGE.YES')
                    : $t('CASE_TICKETS.CHANGE.NO')
                }}</span>
              </div>
              <div class="flex flex-col col-span-2 gap-0.5">
                <span
                  class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
                  >{{ $t('CASE_TICKETS.CHANGE.ROLLBACK_PLAN') }}</span
                >
                <span class="text-sm text-slate-700 dark:text-slate-200">{{
                  changeAttrs.rollback_plan || '—'
                }}</span>
              </div>
            </div>
          </div>
          <!-- Plan-Encuestas — la opinión del cliente de este caso; mandar o llenar una encuesta -->
          <SurveyOpinion
            v-if="ticket && ticket.contact_id"
            class="p-4 mt-4 border rounded-lg border-slate-100 dark:border-slate-700"
            :contact-id="ticket.contact_id"
            :case-ticket-id="ticket.id"
          />
        </div>
        <!-- /sidebar de datos -->
      </div>
      <!-- /Resumen: dos columnas -->

      <!-- ════ Pestaña Casos relacionados: como «Casos del proyecto» ════ -->
      <CaseRelations
        v-if="!isProject && ticket"
        v-show="currentTabKey === 'relations'"
        :ticket="ticket"
        :relations="relations"
        @open="openRelatedTicket"
        @changed="$store.dispatch('caseTickets/fetchRelations', ticketId)"
      />

      <!-- ════ Pestaña IA: Respuesta sugerida desde KB (3C) ════ -->
      <div
        v-if="replyEnabled"
        v-show="currentTabKey === 'ai'"
        class="p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
      >
        <div class="flex items-center justify-between gap-2 mb-3">
          <div class="flex items-center gap-2">
            <fluent-icon
              icon="wand"
              size="18"
              class="text-teal-600 dark:text-teal-300"
            />
            <h3
              class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
            >
              {{ $t('CASE_TICKETS.AI.REPLY.TITLE') }}
            </h3>
          </div>
          <woot-button
            size="small"
            variant="smooth"
            icon="wand"
            :is-loading="isSuggestingReply"
            @click="generateReply"
          >
            {{
              replySuggestion
                ? $t('CASE_TICKETS.AI.REPLY.REGENERATE')
                : $t('CASE_TICKETS.AI.REPLY.GENERATE')
            }}
          </woot-button>
        </div>

        <p
          v-if="!replySuggestion && !isSuggestingReply"
          class="m-0 text-sm text-slate-400 dark:text-slate-500"
        >
          {{ $t('CASE_TICKETS.AI.REPLY.HINT') }}
        </p>

        <template v-if="replySuggestion">
          <p
            v-if="replySuggestion.no_context"
            class="m-0 text-sm text-amber-600 dark:text-amber-400"
          >
            {{ $t('CASE_TICKETS.AI.REPLY.NO_CONTEXT') }}
          </p>
          <template v-else>
            <div
              class="p-3 text-sm whitespace-pre-line rounded-lg bg-teal-50 text-slate-700 dark:bg-teal-900/20 dark:text-slate-200"
            >
              {{ replySuggestion.reply }}
            </div>
            <div
              v-if="replySuggestion.sources && replySuggestion.sources.length"
              class="flex flex-wrap items-center gap-1.5 mt-2"
            >
              <span class="text-xs text-slate-400 dark:text-slate-500"
                >{{ $t('CASE_TICKETS.AI.REPLY.SOURCES') }}:</span
              >
              <span
                v-for="(src, idx) in replySuggestion.sources"
                :key="idx"
                class="px-1.5 py-0.5 text-xs rounded bg-slate-100 text-slate-600 dark:bg-slate-700 dark:text-slate-300"
                >{{ src.title }}</span
              >
            </div>
            <div class="flex justify-end gap-2 mt-3">
              <woot-button
                v-if="ticket.conversation_display_id"
                size="small"
                variant="smooth"
                icon="arrow-reply"
                @click="useReplyInConversation"
              >
                {{ $t('CASE_TICKETS.AI.REPLY.USE_IN_CONVERSATION') }}
              </woot-button>
              <woot-button
                size="small"
                variant="clear"
                :icon="replyCopied ? 'checkmark' : 'copy'"
                @click="copyReply"
              >
                {{
                  replyCopied
                    ? $t('CASE_TICKETS.AI.REPLY.COPIED_BTN')
                    : $t('CASE_TICKETS.AI.REPLY.COPY')
                }}
              </woot-button>
            </div>
          </template>
        </template>
      </div>

      <!-- Resumen + causa raíz (3E) -->
      <div
        v-if="summarizeEnabled"
        v-show="currentTabKey === 'ai'"
        class="p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
      >
        <div class="flex items-center justify-between gap-2 mb-3">
          <div class="flex items-center gap-2">
            <fluent-icon
              icon="wand"
              size="18"
              class="text-indigo-600 dark:text-indigo-300"
            />
            <h3
              class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
            >
              {{ $t('CASE_TICKETS.AI.SUMMARY.TITLE') }}
            </h3>
          </div>
          <woot-button
            size="small"
            variant="smooth"
            icon="wand"
            :is-loading="isSummarizing"
            @click="generateSummary"
          >
            {{
              summaryResult
                ? $t('CASE_TICKETS.AI.SUMMARY.REGENERATE')
                : $t('CASE_TICKETS.AI.SUMMARY.GENERATE')
            }}
          </woot-button>
        </div>
        <p
          v-if="!summaryResult && !isSummarizing"
          class="m-0 text-sm text-slate-400 dark:text-slate-500"
        >
          {{ $t('CASE_TICKETS.AI.SUMMARY.HINT') }}
        </p>
        <div v-if="summaryResult" class="flex flex-col gap-3">
          <div v-if="summaryResult.summary" class="flex flex-col gap-1">
            <span
              class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
              >{{ $t('CASE_TICKETS.AI.SUMMARY.SUMMARY_LABEL') }}</span
            >
            <p class="m-0 text-sm text-slate-700 dark:text-slate-200">
              {{ summaryResult.summary }}
            </p>
          </div>
          <div v-if="summaryResult.root_cause" class="flex flex-col gap-1">
            <span
              class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
              >{{ $t('CASE_TICKETS.AI.SUMMARY.ROOT_CAUSE_LABEL') }}</span
            >
            <p class="m-0 text-sm text-slate-700 dark:text-slate-200">
              {{ summaryResult.root_cause }}
            </p>
          </div>
          <div
            v-if="summaryResult.suggested_solution"
            class="flex flex-col gap-1"
          >
            <span
              class="text-xs tracking-wide uppercase text-slate-400 dark:text-slate-500"
              >{{ $t('CASE_TICKETS.AI.SUMMARY.SOLUTION_LABEL') }}</span
            >
            <p class="m-0 text-sm text-slate-700 dark:text-slate-200">
              {{ summaryResult.suggested_solution }}
            </p>
          </div>
        </div>
      </div>

      <!-- Detección de repetidos (3D) -->
      <div
        v-if="duplicateEnabled"
        v-show="currentTabKey === 'ai'"
        class="p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
      >
        <div class="flex items-center justify-between gap-2 mb-3">
          <div class="flex items-center gap-2">
            <fluent-icon
              icon="wand"
              size="18"
              class="text-rose-600 dark:text-rose-300"
            />
            <h3
              class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
            >
              {{ $t('CASE_TICKETS.AI.DUPLICATE.TITLE') }}
            </h3>
          </div>
          <woot-button
            size="small"
            variant="smooth"
            icon="wand"
            :is-loading="isDetectingDuplicates"
            @click="detectDuplicates"
          >
            {{
              duplicateResult
                ? $t('CASE_TICKETS.AI.DUPLICATE.RESCAN')
                : $t('CASE_TICKETS.AI.DUPLICATE.SCAN')
            }}
          </woot-button>
        </div>
        <p
          v-if="!duplicateResult && !isDetectingDuplicates"
          class="m-0 text-sm text-slate-400 dark:text-slate-500"
        >
          {{ $t('CASE_TICKETS.AI.DUPLICATE.HINT') }}
        </p>
        <template v-if="duplicateResult">
          <p
            v-if="!duplicateResult.matches.length"
            class="m-0 text-sm text-slate-400 dark:text-slate-500"
          >
            {{ $t('CASE_TICKETS.AI.DUPLICATE.NONE') }}
          </p>
          <template v-else>
            <div
              v-if="duplicateResult.suggest_problem"
              class="flex items-start gap-2 p-2.5 mb-3 text-sm rounded-lg bg-rose-50 text-rose-700 dark:bg-rose-900/20 dark:text-rose-300"
            >
              <fluent-icon
                icon="warning"
                size="16"
                class="mt-0.5 flex-shrink-0"
              />
              <span>{{ $t('CASE_TICKETS.AI.DUPLICATE.SUGGEST_PROBLEM') }}</span>
            </div>
            <div class="flex flex-col gap-2">
              <div
                v-for="m in duplicateResult.matches"
                :key="m.id"
                class="flex items-center gap-3 p-2.5 border rounded-lg border-slate-75 dark:border-slate-700 bg-slate-25 dark:bg-slate-800"
              >
                <span
                  class="px-1.5 py-0.5 text-xs font-medium rounded-full bg-rose-100 text-rose-700 dark:bg-rose-800 dark:text-rose-100"
                  >{{ Math.round(m.similarity * 100) }}%</span
                >
                <button
                  type="button"
                  class="flex-1 min-w-0 text-left"
                  @click="goToTicket(m.id)"
                >
                  <span
                    class="font-mono text-xs text-slate-400 dark:text-slate-500"
                    >{{ m.folio }}</span
                  >
                  <span
                    class="block text-sm truncate text-slate-700 dark:text-slate-200"
                    >{{ m.title }}</span
                  >
                </button>
                <woot-button
                  size="tiny"
                  variant="smooth"
                  icon="link"
                  :is-loading="linkingDuplicateId === m.id"
                  @click="linkDuplicate(m)"
                >
                  {{ $t('CASE_TICKETS.AI.DUPLICATE.LINK') }}
                </woot-button>
              </div>
            </div>
          </template>
        </template>
      </div>

      <!-- Seguimiento sugerido (3F) -->
      <div
        v-if="followUpEnabled"
        v-show="currentTabKey === 'ai'"
        class="p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
      >
        <div class="flex items-center justify-between gap-2 mb-3">
          <div class="flex items-center gap-2">
            <fluent-icon
              icon="wand"
              size="18"
              class="text-emerald-600 dark:text-emerald-300"
            />
            <h3
              class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
            >
              {{ $t('CASE_TICKETS.AI.FOLLOWUP.TITLE') }}
            </h3>
            <span
              v-if="pendingFollowUp && !followUpResult"
              class="px-1.5 py-0.5 text-[10px] font-medium rounded-full bg-emerald-100 text-emerald-700 dark:bg-emerald-800 dark:text-emerald-100"
              >{{ $t('CASE_TICKETS.AI.FOLLOWUP.AUTO_BADGE') }}</span
            >
          </div>
          <woot-button
            size="small"
            variant="smooth"
            icon="wand"
            :is-loading="isFollowingUp"
            @click="generateFollowUp"
          >
            {{
              followUpMessage
                ? $t('CASE_TICKETS.AI.FOLLOWUP.REGENERATE')
                : $t('CASE_TICKETS.AI.FOLLOWUP.GENERATE')
            }}
          </woot-button>
        </div>
        <p
          v-if="!followUpMessage && !isFollowingUp"
          class="m-0 text-sm text-slate-400 dark:text-slate-500"
        >
          {{ $t('CASE_TICKETS.AI.FOLLOWUP.HINT') }}
        </p>
        <template v-if="followUpMessage">
          <div
            class="p-3 text-sm whitespace-pre-line rounded-lg bg-emerald-50 text-slate-700 dark:bg-emerald-900/20 dark:text-slate-200"
          >
            {{ followUpMessage }}
          </div>
          <div class="flex justify-end mt-3">
            <woot-button
              size="small"
              variant="clear"
              :icon="followUpCopied ? 'checkmark' : 'copy'"
              @click="copyFollowUp"
            >
              {{
                followUpCopied
                  ? $t('CASE_TICKETS.AI.FOLLOWUP.COPIED_BTN')
                  : $t('CASE_TICKETS.AI.FOLLOWUP.COPY')
              }}
            </woot-button>
          </div>
        </template>
      </div>

      <!-- ════ Pestaña Notas internas — tabla + modal, como Tareas ════ -->
      <TicketNotes
        ref="ticketNotes"
        :key="`notes-${ticket.id}`"
        :class="{ 'case-tab-hidden': currentTabKey !== 'notes' }"
        :ticket-id="ticket.id"
        :is-frozen="isFrozen"
        class="flex-1 min-h-0"
        @count="noteCount = $event"
        @changed="onNotesChanged"
      />

      <!-- ════ Pestaña Pendientes (Plan Actividad del caso P3) ════
           Dos sub-pestañas: Tareas (la lista de verificación, puede ser larga) y
           Tareas agendadas. flex-none: cada tabla toma su alto y la pestaña hace
           scroll. -->
      <div
        v-if="currentTabKey === 'pending'"
        class="flex items-center justify-between gap-3"
      >
        <div
          class="flex p-0.5 rounded-lg bg-slate-100 dark:bg-slate-700/50 gap-0.5"
        >
          <button
            v-for="view in pendingViews"
            :key="view.key"
            type="button"
            class="flex items-center gap-1.5 px-3 py-1.5 text-sm font-medium rounded-md transition-colors"
            :class="
              pendingView === view.key
                ? 'bg-white dark:bg-slate-800 text-woot-600 dark:text-woot-300 shadow-sm'
                : 'text-slate-500 dark:text-slate-400 hover:text-slate-700 dark:hover:text-slate-200'
            "
            @click="pendingView = view.key"
          >
            <fluent-icon :icon="view.icon" size="14" />
            {{ view.label }}
            <!-- pendientes/total: «1/3» = falta 1 de 3 -->
            <span
              v-if="view.count"
              class="text-xs text-slate-400"
              :title="
                $t('CASE_TICKETS.DETAIL_TABS.PENDING_OF', {
                  pending: view.pending,
                  total: view.count,
                })
              "
            >
              {{ view.pending }}/{{ view.count }}
            </span>
          </button>
        </div>
        <!-- Tareas con el cliente — el enlace del portal de su organización (o contacto) -->
        <div
          v-if="pendingView === 'tasks' && portalOwner"
          class="flex items-center gap-2 ml-auto"
        >
          <span class="text-xs text-slate-500">{{
            $t('CLIENT_PORTAL_LINK.TITLE')
          }}</span>
          <ClientPortalLinkCard :owner="portalOwner" compact />
        </div>
        <!-- El «nuevo» de la sub-pestaña abierta (antes en el renglón de título de cada tabla) -->
        <woot-button
          v-if="!isFrozen"
          size="small"
          icon="add"
          @click="
            pendingView === 'meetings'
              ? $refs.ticketMeetings.openCreate()
              : $refs[
                  pendingView === 'recurring'
                    ? 'ticketRecurring'
                    : 'ticketTasks'
                ].openCreate()
          "
        >
          {{
            pendingView === 'meetings'
              ? $t('CASE_TICKETS.MEETINGS.ADD_NEW')
              : $t('CASE_TICKETS.TASKS.ADD')
          }}
        </woot-button>
      </div>
      <TicketTasks
        ref="ticketTasks"
        :key="`tasks-${ticket.id}`"
        :class="{
          'case-tab-hidden':
            currentTabKey !== 'pending' || pendingView !== 'tasks',
        }"
        :ticket-id="ticket.id"
        :is-frozen="isFrozen"
        :allow-milestones="isProject"
        urgent-first
        only="single"
        class="flex-none"
        @saved="onTasksSaved"
        @recurringSaved="reloadTasks"
        @count="taskCount = $event"
        @pending="taskPending = $event"
        @addNote="openNoteForTask"
        @viewNotes="openNotesForTask"
        @addMeeting="openMeetingForTask"
        @viewMeetings="openMeetingsForTask"
        @meetingsChanged="
          $refs.ticketMeetings && $refs.ticketMeetings.refresh()
        "
      />

      <!-- ════ Tareas que se repiten: sus series arriba y las tareas que ya salieron (se quitan de «Tareas») ════ -->
      <TicketTasks
        ref="ticketRecurring"
        :key="`recurring-${ticket.id}`"
        :class="{
          'case-tab-hidden':
            currentTabKey !== 'pending' || pendingView !== 'recurring',
        }"
        :ticket-id="ticket.id"
        :is-frozen="isFrozen"
        :allow-milestones="isProject"
        urgent-first
        only="recurring"
        class="flex-none"
        @saved="onTasksSaved"
        @recurringSaved="reloadTasks"
        @count="recurringCount = $event"
        @pending="recurringPending = $event"
        @addNote="openNoteForTask"
        @viewNotes="openNotesForTask"
        @addMeeting="openMeetingForTask"
        @viewMeetings="openMeetingsForTask"
        @meetingsChanged="
          $refs.ticketMeetings && $refs.ticketMeetings.refresh()
        "
      />

      <!-- ════ …y debajo Tareas agendadas (F2) — tabla + modal, como Notas ════ -->
      <TicketMeetings
        ref="ticketMeetings"
        :key="`meetings-${ticket.id}`"
        :class="{
          'case-tab-hidden':
            currentTabKey !== 'pending' || pendingView !== 'meetings',
        }"
        :ticket-id="ticket.id"
        :is-frozen="isFrozen"
        :contact-email="ticket.contact_email || ''"
        :create-defaults="visitDefaults"
        class="flex-none"
        @count="meetingCount = $event"
        @pending="meetingPending = $event"
        @changed="onMeetingsChanged"
        @tasksChanged="$refs.ticketTasks && $refs.ticketTasks.load()"
        @viewTask="openTaskFromMeeting"
      />

      <!-- ════ Pestaña Proyecto (Plan-Clase-Proyecto P1) ════ -->
      <div
        v-if="isProject"
        v-show="currentTabKey === 'project'"
        class="flex-1 min-h-0 p-4 overflow-y-auto"
      >
        <div class="flex flex-col gap-4">
          <ProjectPanel :ticket="ticket" @updated="refetch" />
          <ProjectTimeline :ticket="ticket" @open="openRelatedTicket" />
        </div>
      </div>

      <!-- ════ Pestaña Casos del proyecto (Plan-Clase-Proyecto P2) ════ -->
      <div
        v-if="isProject"
        v-show="currentTabKey === 'project_cases'"
        class="flex-1 min-h-0 p-4 overflow-y-auto"
      >
        <ProjectChildren
          :key="`project-cases-${ticket.id}`"
          :ticket="ticket"
          @changed="onProjectChildrenChanged"
          @open="openRelatedTicket"
        />
      </div>

      <!-- ════ Pestaña Taller (Plan-Servicio-Taller-Equipos): equipo, recepción, lecturas, refacciones y margen ════ -->
      <div
        v-if="ticket && ticket.workshop"
        v-show="currentTabKey === 'workshop'"
        class="flex flex-col flex-1 min-h-0 gap-4 p-4 overflow-y-auto"
      >
        <WorkshopPanel :ticket="ticket" @updated="refetch" />
      </div>

      <!-- ════ Pestaña Pedidos al proveedor (Plan-Organizador-Sectores F1.4) ════ -->
      <div
        v-if="showPurchases"
        v-show="currentTabKey === 'purchases'"
        class="flex flex-col flex-1 min-h-0 gap-4 p-4 overflow-y-auto"
      >
        <PurchasesPanel :key="`purchases-${ticket.id}`" :ticket="ticket" />
      </div>

      <!-- ════ Pestaña Conceptos (orden de trabajo) ════ -->
      <div
        v-if="isWorkOrder"
        v-show="currentTabKey === 'concepts'"
        class="flex flex-col flex-1 min-h-0 gap-4 p-4 overflow-y-auto"
      >
        <!-- Plan-Trabajo-Campo R1 — reporte de servicio (checklist, bitácora, horas) -->
        <ServiceReportPanel :ticket="ticket" @updated="refetch" />
        <WorkOrderPanel
          :ticket="ticket"
          as-tab
          @updated="refetch"
          @schedule="scheduleVisit"
        />
      </div>

      <!-- ════ Pestaña Archivos (expediente del cliente, 2026-12-10) ════ -->
      <div
        v-if="ticket && currentTabKey === 'files'"
        class="flex-1 min-h-0 p-4 overflow-y-auto"
      >
        <ClientFilesPanel :case-ticket-id="ticket.id" />
      </div>

      <!-- ════ Pestaña Cotizaciones (Plan-Catalogo-Cotizaciones) ════ -->
      <div
        v-if="ticket && ticket.contact_id"
        v-show="currentTabKey === 'quotes'"
        class="flex-1 min-h-0 p-4 overflow-y-auto"
      >
        <QuotesPanel :ticket="ticket" @count="quoteCount = $event" />
      </div>

      <!-- ════ Plan Actividad del caso — pestaña principal ════ -->
      <CaseActivity
        v-if="currentTabKey === 'activity'"
        :ticket="ticket"
        :refresh-key="`${ticket.updated_at}-${events.length}-${activityTick}`"
        @openTab="openDetailTab"
      />
      <!-- ════ Pestaña Avance del ticket (2L) — 3 vistas conmutables ════ -->
      <JourneyView
        v-show="currentTabKey === 'journey'"
        :events="events"
        :ticket="ticket"
        :is-fetching="isFetchingEvents"
      />
    </div>

    <!-- Modal de escalamiento (2D) -->
    <woot-modal
      v-if="showEscalateModal"
      :show="showEscalateModal"
      :on-close="() => (showEscalateModal = false)"
      size="small"
    >
      <div class="flex flex-col h-auto overflow-auto">
        <woot-modal-header
          :header-title="
            $t('CASE_TICKETS.ESCALATION.TITLE', { level: escalationLabel })
          "
        />
        <form
          class="flex flex-col self-stretch w-full gap-4 pb-8"
          @submit.prevent="confirmEscalate"
        >
          <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
            {{ $t('CASE_TICKETS.ESCALATION.HELP') }}
          </p>
          <label class="flex flex-col gap-1">
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.ESCALATION.TEAM_LABEL') }}</span
            >
            <select v-model="escalateForm.team_id" class="input">
              <option value="">
                {{ $t('CASE_TICKETS.ESCALATION.NO_TEAM') }}
              </option>
              <option v-for="tm in teams" :key="tm.id" :value="tm.id">
                {{ tm.name }}
              </option>
            </select>
          </label>
          <label class="flex flex-col gap-1">
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.ESCALATION.REASON_LABEL') }}</span
            >
            <textarea
              v-model="escalateForm.reason"
              class="input"
              rows="3"
              :placeholder="$t('CASE_TICKETS.ESCALATION.REASON_PLACEHOLDER')"
            />
          </label>
          <div class="flex justify-end gap-2 mt-2">
            <woot-button
              variant="clear"
              color-scheme="secondary"
              type="button"
              @click="showEscalateModal = false"
            >
              {{ $t('CASE_TICKETS.ESCALATION.CANCEL') }}
            </woot-button>
            <woot-button
              type="submit"
              color-scheme="warning"
              :is-loading="isTransitioning"
            >
              {{ $t('CASE_TICKETS.ESCALATION.CONFIRM') }}
            </woot-button>
          </div>
        </form>
      </div>
    </woot-modal>

    <AssignClientModal
      v-if="showAssignClient && ticket"
      :show="showAssignClient"
      :ticket="ticket"
      @assigned="onClientAssigned"
      @close="showAssignClient = false"
    />

    <!-- @tickets_cases — Edición del ticket (mismo modal que el alta) -->
    <CaseTicketInternalModal
      v-if="showEditModal && ticket"
      :show="showEditModal"
      :ticket="ticket"
      @updated="onTicketEdited"
      @close="showEditModal = false"
    />

    <!-- @tickets_cases — Reapertura de ticket cerrado (motivo OBLIGATORIO) -->
    <woot-modal
      v-if="showReopenModal"
      :show="showReopenModal"
      :on-close="() => (showReopenModal = false)"
      size="small"
    >
      <div class="flex flex-col h-auto overflow-auto">
        <woot-modal-header
          :header-title="$t('CASE_TICKETS.REOPEN.MODAL_TITLE')"
        />
        <form
          class="flex flex-col self-stretch w-full gap-4 pb-8"
          @submit.prevent="confirmReopen"
        >
          <label class="flex flex-col gap-1">
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
            >
              {{ $t('CASE_TICKETS.REOPEN.REASON_LABEL') }}
            </span>
            <textarea
              ref="reopenInput"
              v-model="reopenReason"
              rows="4"
              class="input"
              :placeholder="$t('CASE_TICKETS.REOPEN.REASON_PLACEHOLDER')"
            />
          </label>

          <p
            class="flex items-center gap-1.5 m-0 px-3 py-2 text-xs rounded-md bg-amber-50 text-amber-800 dark:bg-amber-900/20 dark:text-amber-200"
          >
            <fluent-icon icon="info" size="14" />
            {{ $t('CASE_TICKETS.REOPEN.HINT') }}
          </p>

          <div class="flex justify-end gap-2">
            <woot-button
              variant="clear"
              color-scheme="secondary"
              type="button"
              @click="showReopenModal = false"
            >
              {{ $t('CASE_TICKETS.REOPEN.CANCEL') }}
            </woot-button>
            <woot-button
              type="submit"
              color-scheme="alert"
              :disabled="!reopenReason.trim()"
              :is-loading="isReopening"
            >
              {{ $t('CASE_TICKETS.REOPEN.CONFIRM') }}
            </woot-button>
          </div>
        </form>
      </div>
    </woot-modal>

    <!-- @tickets_cases — Motivo opcional al cambiar de estado (osTicket) -->
    <woot-modal
      v-if="showReasonModal"
      :show="showReasonModal"
      :on-close="() => (showReasonModal = false)"
      size="small"
    >
      <div class="flex flex-col h-auto overflow-auto">
        <woot-modal-header
          :header-title="
            $t('CASE_TICKETS.STATUS_QUICK.REASON_TITLE', {
              status: statusLabel(pendingStatus),
            })
          "
        />
        <form
          class="flex flex-col self-stretch w-full gap-4 pb-8"
          @submit.prevent="confirmTransition"
        >
          <label class="flex flex-col gap-1">
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
            >
              {{ $t('CASE_TICKETS.STATUS_QUICK.REASON_LABEL') }}
            </span>
            <textarea
              ref="reasonInput"
              v-model="transitionReason"
              rows="3"
              class="input"
              :placeholder="$t('CASE_TICKETS.STATUS_QUICK.REASON_PLACEHOLDER')"
            />
          </label>

          <!-- @tickets_cases F5 (§11.2) — reuniones futuras del ticket. Se
               muestran SIEMPRE; la casilla viene marcada solo si el estado
               destino es terminal. Cancelar no se deshace, y se dice. -->
          <div
            v-if="orphanMeetings.length"
            class="flex flex-col gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-600"
          >
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
            >
              {{
                $t('CASE_TICKETS.STATUS_QUICK.MEETINGS_TITLE', {
                  count: orphanMeetings.length,
                })
              }}
            </span>
            <ul class="m-0 list-none">
              <li
                v-for="m in orphanMeetings"
                :key="m.id"
                class="flex items-center gap-2 py-0.5 text-sm text-slate-600 dark:text-slate-300"
              >
                <span class="font-mono text-xs">{{ m.folio }}</span>
                <span class="truncate">{{ m.title }}</span>
                <span class="text-xs text-slate-400">{{
                  formatDate(m.starts_at)
                }}</span>
              </li>
            </ul>
            <label class="flex items-center gap-2 m-0">
              <input
                v-model="cancelOrphanMeetings"
                type="checkbox"
                class="m-0"
              />
              <span class="text-sm text-slate-700 dark:text-slate-200">{{
                $t('CASE_TICKETS.STATUS_QUICK.MEETINGS_CANCEL')
              }}</span>
            </label>
            <p
              v-if="cancelOrphanMeetings"
              class="m-0 text-xs text-amber-700 dark:text-amber-300"
            >
              {{ $t('CASE_TICKETS.STATUS_QUICK.MEETINGS_IRREVERSIBLE') }}
            </p>
          </div>

          <div class="flex justify-end gap-2 mt-2">
            <woot-button
              variant="clear"
              color-scheme="secondary"
              type="button"
              @click="showReasonModal = false"
            >
              {{ $t('CASE_TICKETS.STATUS_QUICK.REASON_CANCEL') }}
            </woot-button>
            <woot-button
              type="submit"
              color-scheme="primary"
              :is-loading="isTransitioning"
            >
              {{ $t('CASE_TICKETS.STATUS_QUICK.REASON_CONFIRM') }}
            </woot-button>
          </div>
        </form>
      </div>
    </woot-modal>

    <!-- Modal de relación (2E) -->
    <woot-modal
      v-if="showRelationModal"
      :show="showRelationModal"
      :on-close="() => (showRelationModal = false)"
      size="small"
    >
      <div class="flex flex-col h-auto overflow-auto">
        <woot-modal-header
          :header-title="$t('CASE_TICKETS.RELATIONS.MODAL_TITLE')"
        />
        <form
          class="flex flex-col self-stretch w-full gap-4 pb-8"
          @submit.prevent="confirmRelation"
        >
          <label class="flex flex-col gap-1">
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.RELATIONS.TYPE_LABEL') }}</span
            >
            <select v-model="relationForm.relation_type" class="input">
              <option v-for="rt in relationTypeOptions" :key="rt" :value="rt">
                {{ relationTypeLabel(rt) }}
              </option>
            </select>
          </label>

          <label class="flex flex-col gap-1">
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.RELATIONS.SEARCH_LABEL') }}</span
            >
            <input
              v-model="relationQuery"
              type="text"
              class="input"
              :placeholder="$t('CASE_TICKETS.RELATIONS.SEARCH_PLACEHOLDER')"
              @input="onRelationSearch"
            />
          </label>

          <div
            v-if="isSearchingTickets"
            class="text-sm text-slate-400 dark:text-slate-500"
          >
            {{ $t('CASE_TICKETS.RELATIONS.SEARCHING') }}
          </div>
          <ul
            v-else-if="relationResults.length"
            class="flex flex-col gap-1 p-0 m-0 overflow-y-auto list-none max-h-48"
          >
            <li
              v-for="r in relationResults"
              :key="r.id"
              class="flex items-center gap-2 px-3 py-2 text-sm rounded-md cursor-pointer hover:bg-slate-50 dark:hover:bg-slate-700"
              @click="selectRelationResult(r)"
            >
              <span class="font-mono text-xs text-slate-400">{{
                r.folio || `#${r.id}`
              }}</span>
              <span class="truncate text-slate-700 dark:text-slate-200">{{
                r.title
              }}</span>
            </li>
          </ul>
          <div
            v-else-if="relationQuery.length >= 2 && !relationSelected"
            class="text-sm text-slate-400 dark:text-slate-500"
          >
            {{ $t('CASE_TICKETS.RELATIONS.NO_RESULTS') }}
          </div>

          <div
            v-if="relationSelected"
            class="px-3 py-2 text-sm rounded-md bg-slate-50 dark:bg-slate-700/50 text-slate-700 dark:text-slate-200"
          >
            {{ $t('CASE_TICKETS.RELATIONS.SELECTED') }}
            <strong>{{
              relationSelected.folio || `#${relationSelected.id}`
            }}</strong>
            — {{ relationSelected.title }}
          </div>

          <div class="flex justify-end gap-2 mt-2">
            <woot-button
              variant="clear"
              color-scheme="secondary"
              type="button"
              @click="showRelationModal = false"
            >
              {{ $t('CASE_TICKETS.RELATIONS.CANCEL') }}
            </woot-button>
            <woot-button
              type="submit"
              color-scheme="primary"
              :disabled="!relationSelected"
              :is-loading="relationsUiFlags.isSaving"
            >
              {{ $t('CASE_TICKETS.RELATIONS.CONFIRM') }}
            </woot-button>
          </div>
        </form>
      </div>
    </woot-modal>

    <!-- Confirmar eliminación de relación (2E) -->
    <woot-delete-modal
      v-if="showDeleteRelation"
      :show="showDeleteRelation"
      :on-close="() => (showDeleteRelation = false)"
      :on-confirm="confirmDeleteRelation"
      :title="$t('CASE_TICKETS.RELATIONS.DELETE.TITLE')"
      :message="$t('CASE_TICKETS.RELATIONS.DELETE.MESSAGE')"
      :confirm-text="$t('CASE_TICKETS.RELATIONS.DELETE.YES')"
      :reject-text="$t('CASE_TICKETS.RELATIONS.DELETE.NO')"
    />

    <!-- Modal de detalles Problema/Cambio (2F) -->
    <woot-modal
      v-if="showDetailsModal"
      :show="showDetailsModal"
      :on-close="() => (showDetailsModal = false)"
      size="small"
    >
      <div class="flex flex-col h-auto overflow-auto">
        <woot-modal-header
          :header-title="
            isProblem
              ? $t('CASE_TICKETS.PROBLEM.MODAL_TITLE')
              : $t('CASE_TICKETS.CHANGE.MODAL_TITLE')
          "
        />
        <form
          class="flex flex-col self-stretch w-full gap-4 pb-8"
          @submit.prevent="saveDetails"
        >
          <!-- Problema -->
          <template v-if="isProblem">
            <label class="flex flex-col gap-1">
              <span
                class="text-sm font-medium text-slate-700 dark:text-slate-200"
                >{{ $t('CASE_TICKETS.PROBLEM.ROOT_CAUSE') }}</span
              >
              <textarea
                v-model="detailsForm.root_cause"
                class="input"
                rows="3"
              />
            </label>
            <label class="flex flex-col gap-1">
              <span
                class="text-sm font-medium text-slate-700 dark:text-slate-200"
                >{{ $t('CASE_TICKETS.PROBLEM.WORKAROUND') }}</span
              >
              <textarea
                v-model="detailsForm.workaround"
                class="input"
                rows="3"
              />
            </label>
          </template>
          <!-- Cambio -->
          <template v-else>
            <label class="flex flex-col gap-1">
              <span
                class="text-sm font-medium text-slate-700 dark:text-slate-200"
                >{{ $t('CASE_TICKETS.CHANGE.RISK_LEVEL') }}</span
              >
              <select v-model="detailsForm.risk_level" class="input">
                <option v-for="rl in riskLevelOptions" :key="rl" :value="rl">
                  {{ riskLabel(rl) }}
                </option>
              </select>
            </label>
            <label class="flex items-center gap-2">
              <input
                v-model="detailsForm.requires_approval"
                type="checkbox"
                class="m-0"
              />
              <span
                class="text-sm font-medium text-slate-700 dark:text-slate-200"
                >{{ $t('CASE_TICKETS.CHANGE.REQUIRES_APPROVAL') }}</span
              >
            </label>
            <label class="flex flex-col gap-1">
              <span
                class="text-sm font-medium text-slate-700 dark:text-slate-200"
                >{{ $t('CASE_TICKETS.CHANGE.SCHEDULED_WINDOW') }}</span
              >
              <input
                v-model="detailsForm.scheduled_window"
                type="text"
                class="input"
                :placeholder="
                  $t('CASE_TICKETS.CHANGE.SCHEDULED_WINDOW_PLACEHOLDER')
                "
              />
            </label>
            <label class="flex flex-col gap-1">
              <span
                class="text-sm font-medium text-slate-700 dark:text-slate-200"
                >{{ $t('CASE_TICKETS.CHANGE.ROLLBACK_PLAN') }}</span
              >
              <textarea
                v-model="detailsForm.rollback_plan"
                class="input"
                rows="3"
              />
            </label>
          </template>

          <div class="flex justify-end gap-2 mt-2">
            <woot-button
              variant="clear"
              color-scheme="secondary"
              type="button"
              @click="showDetailsModal = false"
            >
              {{ $t('CASE_TICKETS.PROBLEM.CANCEL') }}
            </woot-button>
            <woot-button
              type="submit"
              color-scheme="primary"
              :is-loading="isSavingDetails"
            >
              {{ $t('CASE_TICKETS.PROBLEM.SAVE') }}
            </woot-button>
          </div>
        </form>
      </div>
    </woot-modal>

    <!-- Modal rechazar cambio (2F) -->
    <woot-modal
      v-if="showRejectModal"
      :show="showRejectModal"
      :on-close="() => (showRejectModal = false)"
      size="small"
    >
      <div class="flex flex-col h-auto overflow-auto">
        <woot-modal-header
          :header-title="$t('CASE_TICKETS.CHANGE.REJECT_TITLE')"
        />
        <form
          class="flex flex-col self-stretch w-full gap-4 pb-8"
          @submit.prevent="confirmRejectChange"
        >
          <label class="flex flex-col gap-1">
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.CHANGE.REJECT_REASON') }}</span
            >
            <textarea v-model="rejectReason" class="input" rows="3" />
          </label>
          <div class="flex justify-end gap-2 mt-2">
            <woot-button
              variant="clear"
              color-scheme="secondary"
              type="button"
              @click="showRejectModal = false"
            >
              {{ $t('CASE_TICKETS.CHANGE.CANCEL') }}
            </woot-button>
            <woot-button type="submit" color-scheme="alert">
              {{ $t('CASE_TICKETS.CHANGE.REJECT') }}
            </woot-button>
          </div>
        </form>
      </div>
    </woot-modal>

    <!-- Modal resolver problema con propagación (2F) -->
    <woot-modal
      v-if="showResolveProblemModal"
      :show="showResolveProblemModal"
      :on-close="() => (showResolveProblemModal = false)"
      size="small"
    >
      <div class="flex flex-col h-auto overflow-auto">
        <woot-modal-header
          :header-title="$t('CASE_TICKETS.PROBLEM.RESOLVE_TITLE')"
        />
        <form
          class="flex flex-col self-stretch w-full gap-4 pb-8"
          @submit.prevent="confirmResolveProblem"
        >
          <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
            {{
              $t('CASE_TICKETS.PROBLEM.RESOLVE_HELP', {
                count: relatedIncidentsCount,
              })
            }}
          </p>
          <label class="flex items-center gap-2">
            <input v-model="propagateToIncidents" type="checkbox" class="m-0" />
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.PROBLEM.PROPAGATE') }}</span
            >
          </label>
          <div class="flex justify-end gap-2 mt-2">
            <woot-button
              variant="clear"
              color-scheme="secondary"
              type="button"
              @click="showResolveProblemModal = false"
            >
              {{ $t('CASE_TICKETS.PROBLEM.CANCEL') }}
            </woot-button>
            <woot-button
              type="submit"
              color-scheme="success"
              :is-loading="isTransitioning"
            >
              {{ $t('CASE_TICKETS.PROBLEM.RESOLVE_CONFIRM') }}
            </woot-button>
          </div>
        </form>
      </div>
    </woot-modal>

    <!-- Plan-Clase-Orden-de-Trabajo F2b — elegir el tipo de la orden nueva -->
    <woot-modal
      v-if="showWorkOrderModal"
      :show="showWorkOrderModal"
      :on-close="() => (showWorkOrderModal = false)"
      size="small"
    >
      <div class="flex flex-col h-auto overflow-auto">
        <woot-modal-header :header-title="$t(`${fromCaseBase}.TITLE`)" />
        <form
          class="flex flex-col self-stretch w-full gap-4 pb-8"
          @submit.prevent="createWorkOrder"
        >
          <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
            {{ $t(`${fromCaseBase}.HELP`) }}
          </p>
          <label class="flex flex-col gap-1">
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.MODAL.CASE_TYPE_LABEL') }}</span
            >
            <select v-model="workOrderTypeId" class="input !mb-0">
              <option v-for="t in fromCaseTypes" :key="t.id" :value="t.id">
                {{ t.name }}
              </option>
            </select>
          </label>
          <div class="flex justify-end gap-2 mt-2">
            <woot-button
              variant="clear"
              color-scheme="secondary"
              type="button"
              @click="showWorkOrderModal = false"
            >
              {{ $t('CASE_TICKETS.CLOSURE.CANCEL') }}
            </woot-button>
            <woot-button
              type="submit"
              :disabled="!workOrderTypeId"
              :is-loading="isCreatingWorkOrder"
            >
              {{ $t(`${fromCaseBase}.CONFIRM`) }}
            </woot-button>
          </div>
        </form>
      </div>
    </woot-modal>

    <!-- Modal de cierre documentado (2G) -->
    <woot-modal
      v-if="showCloseModal"
      :show="!askingPendingTasks"
      :on-close="cancelCloseModal"
      size="small"
    >
      <div class="flex flex-col h-auto overflow-auto">
        <woot-modal-header
          :header-title="
            isProject
              ? $t('CASE_TICKETS.PROJECT.CLOSE.TITLE')
              : isWorkOrder
              ? $t('CASE_TICKETS.WORK_ORDER.CLOSE.TITLE')
              : $t('CASE_TICKETS.CLOSURE.MODAL_TITLE')
          "
        />
        <!-- Plan-Clase-Proyecto P1 — cerrar un proyecto: resumen opcional -->
        <form
          v-if="isProject"
          class="flex flex-col self-stretch w-full gap-4 pb-8"
          @submit.prevent="confirmClose"
        >
          <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
            {{ $t('CASE_TICKETS.PROJECT.CLOSE.HELP') }}
          </p>
          <label class="flex flex-col gap-1">
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.PROJECT.CLOSE.SUMMARY') }}</span
            >
            <textarea
              v-model="closeForm.closure_solution"
              class="input !mb-0"
              rows="3"
              :placeholder="$t('CASE_TICKETS.PROJECT.CLOSE.PLACEHOLDER')"
            />
          </label>
          <div class="flex justify-end gap-2 mt-2">
            <woot-button
              variant="clear"
              color-scheme="secondary"
              type="button"
              @click="cancelCloseModal"
            >
              {{ $t('CASE_TICKETS.CLOSURE.CANCEL') }}
            </woot-button>
            <woot-button
              type="submit"
              color-scheme="primary"
              :is-loading="isTransitioning"
            >
              {{ $t('CASE_TICKETS.PROJECT.CLOSE.CONFIRM') }}
            </woot-button>
          </div>
        </form>
        <!-- Plan-Clase-Orden-de-Trabajo F2a — cerrar una orden = conformidad -->
        <form
          v-else-if="isWorkOrder"
          class="flex flex-col self-stretch w-full gap-4 pb-8"
          @submit.prevent="confirmClose"
        >
          <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
            {{ $t('CASE_TICKETS.WORK_ORDER.CLOSE.HELP') }}
          </p>
          <label class="flex flex-col w-40 gap-1">
            <span class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.WORK_ORDER.FIELDS.ACTUAL_HOURS') }} *</span
            >
            <input
              v-model="closeForm.actual_hours"
              type="number"
              min="0"
              step="0.25"
              class="input !mb-0"
            />
          </label>
          <label class="flex flex-col gap-1">
            <span class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.WORK_ORDER.FIELDS.RECEIVED_BY') }} *</span
            >
            <input
              v-model="closeForm.received_by"
              type="text"
              maxlength="255"
              class="input !mb-0"
              :placeholder="
                $t('CASE_TICKETS.WORK_ORDER.CLOSE.RECEIVED_BY_PLACEHOLDER')
              "
            />
          </label>
          <label class="flex flex-col gap-1">
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.WORK_ORDER.FIELDS.NOTE') }}</span
            >
            <textarea
              v-model="closeForm.conformity_note"
              class="input !mb-0"
              rows="3"
              :placeholder="
                $t('CASE_TICKETS.WORK_ORDER.CLOSE.NOTE_PLACEHOLDER')
              "
            />
          </label>
          <div class="flex justify-end gap-2 mt-2">
            <woot-button
              variant="clear"
              color-scheme="secondary"
              type="button"
              @click="cancelCloseModal"
            >
              {{ $t('CASE_TICKETS.CLOSURE.CANCEL') }}
            </woot-button>
            <woot-button
              type="submit"
              color-scheme="primary"
              :disabled="!closeFormValid"
              :is-loading="isTransitioning"
            >
              {{ $t('CASE_TICKETS.WORK_ORDER.CLOSE.CONFIRM') }}
            </woot-button>
          </div>
        </form>
        <form
          v-else
          class="flex flex-col self-stretch w-full gap-4 pb-8"
          @submit.prevent="confirmClose"
        >
          <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
            {{ $t('CASE_TICKETS.CLOSURE.HELP') }}
          </p>
          <woot-button
            v-if="summarizeEnabled"
            type="button"
            size="small"
            variant="smooth"
            icon="wand"
            class="self-start"
            :is-loading="isSummarizing"
            @click="suggestCloseWithAi"
          >
            {{ $t('CASE_TICKETS.AI.SUMMARY.SUGGEST_CLOSE') }}
          </woot-button>
          <label class="flex flex-col gap-1">
            <span class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.CLOSURE.TYPE') }} *</span
            >
            <select v-model="closeForm.closure_type" class="input">
              <option v-for="ct in closureTypeOptions" :key="ct" :value="ct">
                {{ closureTypeLabel(ct) }}
              </option>
            </select>
          </label>
          <label class="flex flex-col gap-1">
            <span class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.CLOSURE.CAUSE') }} *</span
            >
            <textarea
              v-model="closeForm.closure_cause"
              class="input"
              rows="2"
              :placeholder="$t('CASE_TICKETS.CLOSURE.CAUSE_PLACEHOLDER')"
            />
          </label>
          <label class="flex flex-col gap-1">
            <span class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.CLOSURE.SOLUTION') }} *</span
            >
            <textarea
              v-model="closeForm.closure_solution"
              class="input"
              rows="3"
              :placeholder="$t('CASE_TICKETS.CLOSURE.SOLUTION_PLACEHOLDER')"
            />
          </label>
          <label class="flex items-center gap-2">
            <input
              v-model="closeForm.customer_confirmed"
              type="checkbox"
              class="m-0"
            />
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >{{ $t('CASE_TICKETS.CLOSURE.CUSTOMER_CONFIRMED') }}</span
            >
          </label>
          <div class="flex justify-end gap-2 mt-2">
            <woot-button
              variant="clear"
              color-scheme="secondary"
              type="button"
              @click="cancelCloseModal"
            >
              {{ $t('CASE_TICKETS.CLOSURE.CANCEL') }}
            </woot-button>
            <woot-button
              type="submit"
              color-scheme="primary"
              :disabled="!closeFormValid"
              :is-loading="isTransitioning"
            >
              {{ $t('CASE_TICKETS.CLOSURE.CONFIRM') }}
            </woot-button>
          </div>
        </form>
      </div>
    </woot-modal>

    <!-- Modal generar artículo KB (2H) -->
    <woot-modal
      v-if="showArticleModal"
      :show="showArticleModal"
      :on-close="() => (showArticleModal = false)"
      size="medium"
    >
      <div class="flex flex-col h-auto overflow-auto">
        <woot-modal-header :header-title="$t('CASE_TICKETS.KB.MODAL_TITLE')" />
        <form
          class="flex flex-col self-stretch w-full gap-4 pb-8"
          @submit.prevent="confirmGenerateArticle"
        >
          <p
            v-if="!kbPortals.length"
            class="m-0 text-sm text-red-600 dark:text-red-400"
          >
            {{ $t('CASE_TICKETS.KB.NO_PORTAL') }}
          </p>
          <template v-else>
            <div class="flex gap-3">
              <label class="flex flex-col flex-1 gap-1">
                <span
                  class="text-sm font-medium text-slate-700 dark:text-slate-200"
                  >{{ $t('CASE_TICKETS.KB.PORTAL') }}</span
                >
                <select v-model="articleForm.portal_id" class="input">
                  <option v-for="p in kbPortals" :key="p.id" :value="p.id">
                    {{ p.name }}
                  </option>
                </select>
              </label>
              <label class="flex flex-col flex-1 gap-1">
                <span
                  class="text-sm font-medium text-slate-700 dark:text-slate-200"
                  >{{ $t('CASE_TICKETS.KB.CATEGORY') }}</span
                >
                <select v-model="articleForm.category_id" class="input">
                  <option value="">
                    {{ $t('CASE_TICKETS.KB.NO_CATEGORY') }}
                  </option>
                  <option
                    v-for="cat in selectedPortalCategories"
                    :key="cat.id"
                    :value="cat.id"
                  >
                    {{ cat.name }}
                  </option>
                </select>
              </label>
            </div>
            <label class="flex flex-col gap-1">
              <span
                class="text-sm font-medium text-slate-700 dark:text-slate-200"
                >{{ $t('CASE_TICKETS.KB.ARTICLE_TITLE') }}</span
              >
              <input v-model="articleForm.title" type="text" class="input" />
            </label>
            <label class="flex flex-col gap-1">
              <span
                class="text-sm font-medium text-slate-700 dark:text-slate-200"
                >{{ $t('CASE_TICKETS.KB.CONTENT') }}</span
              >
              <textarea v-model="articleForm.content" class="input" rows="8" />
            </label>
            <label class="flex items-center gap-2">
              <input
                v-model="articleForm.published"
                type="checkbox"
                class="m-0"
              />
              <span
                class="text-sm font-medium text-slate-700 dark:text-slate-200"
                >{{ $t('CASE_TICKETS.KB.PUBLISH') }}</span
              >
            </label>
          </template>
          <div class="flex justify-end gap-2 mt-2">
            <woot-button
              variant="clear"
              color-scheme="secondary"
              type="button"
              @click="showArticleModal = false"
            >
              {{ $t('CASE_TICKETS.KB.CANCEL') }}
            </woot-button>
            <woot-button
              type="submit"
              color-scheme="primary"
              :disabled="!kbPortals.length || !articleForm.portal_id"
              :is-loading="isGeneratingArticle"
            >
              {{ $t('CASE_TICKETS.KB.CONFIRM') }}
            </woot-button>
          </div>
        </form>
      </div>
    </woot-modal>

    <!-- ════ Ficha del contacto — cajón deslizante sobre el detalle ════
         ContactInfoPanel es el mismo panel de la página de Contactos: su raíz
         mide w-1/4, que aquí resuelve contra el área invisible (todo el
         detalle), así que ocupa el mismo cuarto de pantalla que en la
         conversación. El fondo no se atenúa: el caso se sigue viendo tal cual y
         la ficha se separa por su sombra. El área sigue capturando el clic
         fuera del panel para cerrarlo. -->
    <transition name="contact-panel">
      <div
        v-if="showContactPanel && ticket.contact_id"
        class="absolute inset-0 z-30 flex justify-end"
        @click.self="closeContactPanel"
      >
        <ContactInfoPanel
          class="case-contact-panel shadow-2xl"
          :contact="contactRecord"
          :on-close="closeContactPanel"
          @panelClose="closeContactPanel"
        />
      </div>
    </transition>

    <CaseTasksOnCloseModal ref="tasksOnClose" />

    <!-- Plan-Clase-Comercial F4 — modales de oportunidad -->
    <OutcomeModal
      v-if="showOutcomeModal && ticket"
      :show="!askingPendingTasks"
      :folio="ticket.folio || `#${ticket.id}`"
      :outcome="outcomePreset"
      :quotes="outcomeQuotes"
      :is-saving="isTransitioning"
      @close="showOutcomeModal = false"
      @confirm="confirmOutcome"
    />
    <PostponeModal
      v-if="showPostponeModal && ticket"
      show
      :folio="ticket.folio || `#${ticket.id}`"
      :current="ticket.is_postponed ? ticket.postponed_until || '' : ''"
      :current-reason-id="
        ticket.is_postponed && ticket.postpone_reason
          ? ticket.postpone_reason.id
          : ''
      "
      :current-note="ticket.is_postponed ? ticket.postpone_note || '' : ''"
      :is-saving="isTransitioning"
      @close="showPostponeModal = false"
      @confirm="confirmPostpone"
    />
  </div>
</template>

<style scoped>
/* Plan Actividad del caso (P4) — pestaña oculta pero montada: su ventana
   (modal fijo) sí se ve, para registrar desde la Actividad sin cambiar de pestaña. */
.case-tab-hidden {
  position: absolute;
  width: 100%;
  height: 0;
  overflow: hidden;
  visibility: hidden;
}
.case-tab-hidden ::v-deep .modal-mask {
  visibility: visible;
}
/* La ficha entra deslizándose desde la derecha; el fondo no se atenúa. */
.contact-panel-enter-active,
.contact-panel-leave-active {
  transition: opacity 0.2s ease;
}
.contact-panel-enter-from,
.contact-panel-leave-to {
  opacity: 0;
}
.contact-panel-enter-active :deep(.case-contact-panel),
.contact-panel-leave-active :deep(.case-contact-panel) {
  transition: transform 0.2s ease;
}
.contact-panel-enter-from :deep(.case-contact-panel),
.contact-panel-leave-to :deep(.case-contact-panel) {
  transform: translateX(100%);
}
</style>
