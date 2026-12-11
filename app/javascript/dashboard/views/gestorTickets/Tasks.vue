<!--
  @tickets_cases — Bandeja de tareas (nivel cuenta)
  Responde "¿qué tengo asignado?" sin entrar ticket por ticket. Ahora usa la
  MISMA tabla nativa (vue-easytable) + modal de edición que las tareas dentro del
  ticket, sumando una columna con el contexto del ticket (folio, tipo, prioridad)
  porque aquí las tareas son de todos los tickets. Paginación en servidor.
-->
<script>
import { mapGetters } from 'vuex';
import { dueDateInput, dueToIso, formatDueDay } from 'dashboard/helper/taskDue'; // vence: solo fecha
import { VeTable } from 'vue-easytable';
import TableFooter from 'dashboard/components/widgets/TableFooter.vue';
import WootMessageEditor from 'dashboard/components/widgets/WootWriter/Editor.vue';
import WootDropdownMenu from 'shared/components/ui/dropdown/DropdownMenu.vue';
import WootDropdownItem from 'shared/components/ui/dropdown/DropdownItem.vue';
import MessageFormatter from 'shared/helpers/MessageFormatter';
import CaseTasksAPI from 'dashboard/api/caseTasks';
import QuickTasksAPI from 'dashboard/api/quickTasks';
import CaseMeetingsAPI from 'dashboard/api/caseMeetings';
import AgendaItemsAPI from 'dashboard/api/agendaItems';
import CancelItemModal from 'dashboard/components/cancel/CancelItemModal.vue'; // cancelar con motivo
import ScheduleTaskModal from 'dashboard/components/convert/ScheduleTaskModal.vue'; // pasarla a la agenda
import { useAlert } from 'dashboard/composables';
import QuickTaskModal from './tasks/QuickTaskModal.vue';
import TaskReportModal from 'dashboard/views/gestorTickets/tasks/TaskReportModal.vue';
import taskReportFlow from 'dashboard/mixins/taskReportFlow';
import rowMenuMixin from 'dashboard/helper/rowMenu'; // menú de la fila (⋮ a la derecha)
import WootDropdownDivider from 'shared/components/ui/dropdown/DropdownDivider.vue';
import TaskHistoryModal from 'dashboard/views/gestorTickets/tasks/TaskHistoryModal.vue';
import caseAiWriter from 'dashboard/mixins/caseAiWriter';
import { LocalStorage } from 'shared/helpers/localStorage';
import MyDay from './tasks/MyDay.vue';
import RecurringTasks from './recurring/RecurringTasks.vue';
import { formatDay } from 'dashboard/helper/caseCommercial';
import {
  allowedAssigneeTabs,
  getUserAccess,
  seesOnlyOwn,
} from 'dashboard/helper/accessHelper';
import {
  ESTIMATE_OPTIONS,
  formatMinutes,
  addDays,
  localDay,
  plannedAfterDue,
} from 'dashboard/helper/caseTaskPriority';

// Filtros rápidos por ámbito de asignación (mismo patrón que el Kanban).
// Plan-Bandeja-Prioridad F1 — «Mi día» (orden sugerido); «Vencidas» se quitó:
// ya está en el filtro «Vence».
// Mi día primero: es con lo que se empieza el día (el menú abre ahí).
const QUICK_FILTERS = [
  { key: 'my_day', label: 'MY_DAY' },
  { key: 'mine', label: 'MINE' },
  { key: 'unassigned', label: 'UNASSIGNED' },
  { key: 'all', label: 'ALL' },
];

// Pestañas de la pantalla: las de arriba más «Que se repiten» (la lista de tareas
// fijas, sin filtros de tareas) después de «Mías».
const RECURRING_TAB = 'recurring';
const TABS = [
  ...QUICK_FILTERS.slice(0, 2),
  { key: RECURRING_TAB, label: 'RECURRING' },
  ...QUICK_FILTERS.slice(2),
];

const PRIORITY_DOT = {
  urgent: 'bg-red-500',
  high: 'bg-orange-500',
  medium: 'bg-blue-500',
  low: 'bg-slate-400',
};

// El backend pagina de 25 en 25 (CaseTasksIndexController::PER_PAGE).
const PER_PAGE = 25;

// Preferencias de filtros por CUENTA + AGENTE: cada quien recupera la bandeja
// como la dejó. No se guarda ni la búsqueda ni la página (son de momento).
const FILTER_PREFS_KEY = 'case_tickets::tasks_filters';
const PERSISTED_FILTERS = [
  'status',
  'due',
  'case_type_id',
  'assignee_id',
  'requester_id',
  'item_type',
];

// Cada pestaña tiene SU juego de filtros: filtrar "Completadas" en Mis tareas no
// debe arrastrarse a Sin asignar. `q` va aquí también (por pestaña) pero no se
// guarda en disco: la búsqueda es de momento.
const defaultTabFilters = () => ({
  status: 'pending',
  due: '',
  assignee_id: '',
  case_type_id: '',
  requester_id: '',
  // @tickets_cases — '' fusiona tareas + reuniones agendadas · 'task' / 'meeting'
  // deja solo uno de los dos.
  item_type: '',
  // Tareas con el cliente — '' todas · 'ours' las nuestras · 'client' las que hace el cliente (de mis casos).
  audience: '',
  q: '',
});

// Columnas ordenables; mismo whitelist que CaseTasksIndexController::SORTABLE_COLUMNS.
const SORTABLE_FIELDS = [
  'sequence',
  'ticket',
  'title',
  'priority',
  'requester',
  'assignee',
  'due_at',
  'planned_on',
  'status',
];

export default {
  name: 'TicketTasksInbox',
  components: {
    VeTable,
    TableFooter,
    WootMessageEditor,
    WootDropdownMenu,
    WootDropdownItem,
    WootDropdownDivider,
    MyDay,
    RecurringTasks,
    QuickTaskModal,
    CancelItemModal,
    ScheduleTaskModal,
    TaskReportModal,
    TaskHistoryModal,
  },
  mixins: [caseAiWriter, taskReportFlow, rowMenuMixin],
  props: {
    // Dentro de Inicio › Mi resumen (pestaña «Mi día»): fija en Mi día, sin el
    // título, «Nueva tarea» ni las pestañas Mías / No asignadas / Todas, y sin
    // cambiar la pestaña que Agenda › Tareas recuerda.
    embedded: { type: Boolean, default: false },
    // Inicio › Mi resumen › Tareas (2026-12-03): incrustada pero con sus pestañas (Mías · Que se repiten ·
    // No asignadas · Todas; Mi día es otra pestaña de Mi resumen); startTab, la que abre (?view= de la dirección).
    withTabs: { type: Boolean, default: false },
    startTab: { type: String, default: '' },
  },
  data() {
    return {
      // Cancelar con motivo: la tarea a cancelar, si está guardando y el error.
      cancelTarget: null,
      scheduleTarget: null,
      scheduleBusy: false,
      scheduleError: '',
      cancelBusy: false,
      cancelError: '',
      // La primera vez abre en Mi día; después, en la última pestaña usada.
      quickFilter: 'my_day',
      // Un juego de filtros por pestaña (ver `filters`, que apunta al de la activa).
      tabFilters: QUICK_FILTERS.reduce(
        (acc, f) => ({ ...acc, [f.key]: defaultTabFilters() }),
        {}
      ),
      searchDebounce: null,
      currentPage: 1,
      perPage: PER_PAGE,
      // Orden en SERVIDOR desde el encabezado de la tabla (igual que el listado
      // de tickets): con paginación de 25 no sirve ordenar solo la página.
      sortBy: '',
      sortOrder: '',
      sortConfig: {},
      sortOption: {
        sortAlways: true,
        sortChange: params => this.onSortChange(params),
      },
      // Modal de edición / lectura (no hay alta: una tarea nace dentro de un ticket).
      showModal: false,
      showQuickTask: false,
      historyTaskId: null, // «Ver historial» de la tarea
      askUnassigned: false, // ¿guardar sin responsable?
      unassignedOk: false,
      editingTask: null,
      reportFromForm: false, // el reporte de cierre se pidió desde el formulario
      viewing: false,
      isSaving: false,
      // Tarea sin caso: «Ligar a un caso» (se liga al guardar). picked = { id, folio, title }.
      linkCase: {
        open: false,
        q: '',
        results: [],
        loading: false,
        picked: null,
      },
      form: {
        title: '',
        description: '',
        assignee_id: '',
        due_at: '',
        status: 'pending',
        priority: 'medium',
        estimated_minutes: '', // Plan-Bandeja-Prioridad F1
        planned_on: '', // «Programada para» (fecha sin hora)
        // Solicitante: fijo si ya existe (requester_locked=true); en tareas
        // antiguas sin solicitante se puede elegir de la lista y se guarda.
        requester_name: '',
        requester_id: '',
        requester_locked: true,
      },
      // Menú de acciones por fila (posición fija fuera de la tabla). { row, top, left }.
      rowMenu: null,
      // Tarea que se está completando desde la fila (para el spinner del botón).
      completingId: null,
      // «Mi día» de otra persona (solo quien ve la agenda de todos); '' = el mío.
      // No se guarda: al recargar vuelves a tu día.
      myDayUserId: '',
      // Confirmación de borrado
      showDeleteConfirm: false,
      pendingDelete: null,
    };
  },
  computed: {
    ...mapGetters({
      tasks: 'caseTickets/getMyTasks',
      meta: 'caseTickets/getMyTasksMeta',
      uiFlags: 'caseTickets/getMyTasksUIFlags',
      types: 'caseTickets/getTypes',
      agents: 'agents/getAgents',
      currentUserID: 'getCurrentUserID',
      currentUser: 'getCurrentUser',
    }),
    // Nombre del agente actual (fallback del solicitante en tareas antiguas).
    currentUserName() {
      return this.currentUser ? this.currentUser.name : '';
    },
    // Campo de `form` sobre el que actúa la IA (mixin caseAiWriter).
    aiFieldName() {
      return 'description';
    },
    isFetching() {
      return this.uiFlags.isFetching;
    },
    totalCount() {
      return this.meta.count || 0;
    },
    // Plan-Roles-Permisos — con Agenda en «solo lo suyo» no hay «Todas» (y «No
    // asignadas» solo si el rol puede tomarlas).
    quickFilters() {
      const access = getUserAccess(
        this.currentUser,
        this.$route.params.accountId
      );
      const allowed = allowedAssigneeTabs(
        access,
        'agenda',
        TABS.map(f => f.key)
      );
      return TABS.filter(
        f => allowed.includes(f.key) && !(this.withTabs && f.key === 'my_day')
      );
    },
    // Mi día en Mi resumen (sin pestañas): el buscador va al inicio del renglón de los filtros. En Tareas va
    // pegado a las pestañas (los filtros ya llenan su renglón).
    searchInFilters() {
      return this.embedded && !this.withTabs;
    },
    activeQuickTabIndex() {
      const i = this.quickFilters.findIndex(f => f.key === this.quickFilter);
      return i < 0 ? 0 : i;
    },
    // Filtros de la pestaña activa (el resto de pestañas conserva los suyos).
    filters() {
      return this.tabFilters[this.quickFilter] || this.tabFilters.mine;
    },
    // @tickets_cases — la bandeja fusiona tareas y reuniones (`item_type`), que
    // vienen de tablas distintas: un `id` de tarea y uno de reunión pueden
    // coincidir, así que la tabla necesita una llave compuesta única por fila.
    tableRows() {
      return this.tasks.map(row => ({
        ...row,
        _row_key: `${row.item_type}-${row.id}`,
      }));
    },
    // El dropdown de responsable solo tiene sentido en Todas: en «Mías» y «Mi
    // día» el responsable ya soy yo y en «No asignadas» no hay responsable.
    showAssigneeFilter() {
      return this.quickFilter === 'all';
    },
    // Plan-Bandeja-Prioridad F1 — «Mi día»: mis pendientes en orden sugerido.
    isMyDay() {
      return this.quickFilter === 'my_day';
    },
    isRecurring() {
      return this.quickFilter === RECURRING_TAB;
    },
    // Administrador / Supervisor (Agenda en «todo»): puede ver el día de otro.
    canSeeOthersDay() {
      const access = getUserAccess(
        this.currentUser,
        this.$route.params.accountId
      );
      return !seesOnlyOwn(access, 'agenda');
    },
    // El día que se está viendo es de otra persona: solo se ve, no se planea.
    viewingOthersDay() {
      return (
        this.canSeeOthersDay &&
        !!this.myDayUserId &&
        Number(this.myDayUserId) !== Number(this.currentUserID)
      );
    },
    myDayUser() {
      if (!this.viewingOthersDay) return null;
      return this.agents.find(a => Number(a.id) === Number(this.myDayUserId));
    },
    estimateOptions() {
      return ESTIMATE_OPTIONS;
    },
    // F4 — «Plan de mi día»: IA encendida, con OpenAI y la acción no apagada.
    dayPlanAi() {
      const c = this.$store.getters['caseTickets/getAiConfig'];
      if (!c || !c.enabled || !c.available) return false;
      return ((c.modes && c.modes.day_plan) || 'suggest') !== 'off';
    },
    // «Programada para» después del vencimiento: se avisa, no se bloquea.
    plannedLate() {
      return plannedAfterDue(this.form.planned_on, dueToIso(this.form.due_at));
    },
    priorityOptions() {
      return this.$t('CASE_TICKETS.PRIORITIES');
    },
    // Solo una tarea pendiente, sin caso y que no sea reunión, al editarla.
    canLinkCase() {
      const task = this.editingTask;
      return (
        !!task &&
        !this.viewing &&
        !task.case_ticket &&
        task.item_type !== 'meeting' &&
        task.status === 'pending'
      );
    },
    isEditing() {
      return !!this.editingTask;
    },
    // Click en la fila abre editar (o ver, si el ticket está cerrado). Ignora el
    // click si cayó sobre un botón/input/enlace (folio, acciones).
    eventCustomOption() {
      return {
        bodyRowEvents: ({ row }) => ({
          click: event => {
            if (event.target.closest('button, input, a')) return;
            // @tickets_cases — una reunión no tiene edición inline en la
            // bandeja: lleva a la ficha del ticket, pestaña Reuniones, donde
            // ya vive todo su flujo (editar/reprogramar/cancelar).
            if (row.item_type === 'meeting') {
              this.openMeetingTicket(row);
            } else if (this.ticketFrozen(row) || row.status !== 'pending') {
              // Caso cerrado, o concluida/cancelada: solo lectura (se reabre primero).
              this.openView(row);
            } else {
              this.openEdit(row);
            }
          },
        }),
      };
    },
    columns() {
      return [
        {
          // Folio consecutivo de la tarea (T001…), coloreado por estado igual
          // que dentro del ticket: verde concluida, rojo atrasada, azul en tiempo.
          // A su izquierda, el botón "…" con el menú de acciones (misma columna).
          field: 'sequence',
          key: 'sequence',
          title: this.$t('CASE_TICKETS.TASKS.TABLE.NUM'),
          align: 'left',
          width: 80,
          sortBy: this.sortConfig.sequence || '',
          renderBodyCell: ({ row }) => (
            <div class="flex items-center gap-2">
              <span
                class={`font-mono text-sm font-semibold whitespace-nowrap ${this.seqClass(
                  row
                )}`}
              >
                {this.seqLabel(row)}
              </span>
            </div>
          ),
        },
        {
          field: 'ticket',
          key: 'ticket',
          title: this.$t('CASE_TICKETS.TASKS.INBOX.TICKET_COL'),
          align: 'left',
          width: 260,
          sortBy: this.sortConfig.ticket || '',
          renderBodyCell: ({ row }) => {
            const t = row.case_ticket;
            if (!t) {
              // Plan-Agenda — tarea agendada sin caso: la fila dice de quién es.
              return row.contact ? (
                <button
                  type="button"
                  class="text-sm text-left truncate hover:underline text-slate-700 dark:text-slate-200"
                  onClick={() => this.openContact(row)}
                >
                  {row.contact.name}
                </button>
              ) : (
                <span class="text-slate-300 dark:text-slate-600">—</span>
              );
            }
            return (
              <div class="min-w-0">
                <button
                  type="button"
                  class={`font-mono text-sm font-semibold hover:underline ${this.slaTextColor(
                    t.sla_status
                  )}`}
                  title={this.$t('CASE_TICKETS.TASKS.INBOX.OPEN_TICKET')}
                  onClick={() => this.openTicket(row)}
                >
                  {t.folio || `#${t.id}`}
                </button>
                <div class="flex items-center gap-1.5 mt-1 min-w-0">
                  {t.case_type ? (
                    <span
                      class="px-1.5 py-0.5 text-[10px] font-medium uppercase tracking-wide rounded text-white flex-shrink-0"
                      style={{ backgroundColor: t.case_type.color }}
                    >
                      {t.case_type.name}
                    </span>
                  ) : null}
                  <span
                    class={`inline-block w-2 h-2 rounded-full flex-shrink-0 ${this.priorityDot(
                      t.priority
                    )}`}
                    title={this.priorityLabel(t.priority)}
                  />
                  <span class="text-xs truncate text-slate-500 dark:text-slate-400">
                    {t.title}
                  </span>
                </div>
              </div>
            );
          },
        },
        {
          field: 'title',
          key: 'title',
          title: this.$t('CASE_TICKETS.TASKS.TABLE.TASK'),
          align: 'left',
          width: 320,
          sortBy: this.sortConfig.title || '',
          renderBodyCell: ({ row }) => (
            <div class="overflow-hidden">
              <p
                class={
                  ['done', 'cancelled'].includes(row.status)
                    ? 'm-0 text-sm truncate line-through text-slate-400 dark:text-slate-500'
                    : 'm-0 text-sm truncate text-slate-800 dark:text-slate-100'
                }
                title={row.title}
              >
                {row.title}
              </p>
              {row.description ? (
                <p
                  class="m-0 mt-0.5 text-xs truncate text-slate-500 dark:text-slate-400"
                  title={this.plainPreview(row.description)}
                >
                  {this.plainPreview(row.description)}
                </p>
              ) : null}
            </div>
          ),
        },
        {
          // Prioridad de la TAREA. No confundir con el punto de color de la
          // columna "Ticket", que es la prioridad del ticket padre.
          field: 'priority',
          key: 'priority',
          title: this.$t('CASE_TICKETS.TASKS.TABLE.PRIORITY'),
          align: 'left',
          width: 115,
          sortBy: this.sortConfig.priority || '',
          renderBodyCell: ({ row }) =>
            // Una reunión no tiene prioridad propia.
            row.item_type === 'meeting' ? (
              <span class="text-slate-300 dark:text-slate-600">—</span>
            ) : (
              <span class="inline-flex items-center gap-1.5 whitespace-nowrap">
                <span
                  class={`inline-block w-2 h-2 rounded-full flex-shrink-0 ${this.priorityDot(
                    row.priority
                  )}`}
                />
                <span class="text-sm text-slate-600 dark:text-slate-300">
                  {this.priorityLabel(row.priority)}
                </span>
              </span>
            ),
        },
        {
          // @tickets_cases — solicitante (quién abrió la tarea). Solo lectura.
          field: 'requester',
          key: 'requester',
          title: this.$t('CASE_TICKETS.TASKS.TABLE.REQUESTER'),
          align: 'left',
          width: 140,
          sortBy: this.sortConfig.requester || '',
          renderBodyCell: ({ row }) =>
            this.requesterName(row) || (
              <span class="text-slate-300 dark:text-slate-600">—</span>
            ),
        },
        {
          field: 'assignee',
          key: 'assignee',
          title: this.$t('CASE_TICKETS.TASKS.TABLE.ASSIGNEE'),
          align: 'left',
          width: 140,
          sortBy: this.sortConfig.assignee || '',
          // La del cliente no lleva responsable: la hace el cliente en su portal.
          renderBodyCell: ({ row }) => {
            if (row.audience === 'client')
              return (
                <span class="text-woot-700 dark:text-woot-300">
                  {this.$t('CASE_TICKETS.TASKS.INBOX.AUDIENCE.CLIENT')}
                </span>
              );
            return (
              this.assigneeName(row) || (
                <span class="text-slate-300 dark:text-slate-600">
                  {this.$t('CASE_TICKETS.TASKS.INBOX.UNASSIGNED')}
                </span>
              )
            );
          },
        },
        {
          field: 'due_at',
          key: 'due_at',
          title: this.$t('CASE_TICKETS.TASKS.TABLE.DUE'),
          align: 'left',
          width: 150,
          sortBy: this.sortConfig.due_at || '',
          renderBodyCell: ({ row }) => (
            <span
              class={
                this.isOverdue(row)
                  ? 'text-xs font-bold text-red-600 dark:text-red-400'
                  : 'text-xs text-slate-600 dark:text-slate-300'
              }
            >
              {(row.item_type === 'meeting'
                ? this.formatDate(row.starts_at)
                : formatDueDay(row.due_at)) || '—'}
            </span>
          ),
        },
        {
          // Plan-Bandeja-Prioridad — «Programada para»: cuándo piensa hacerla
          // quien la hace (el vencimiento es el compromiso). En ámbar si quedó
          // después del vencimiento.
          field: 'planned_on',
          key: 'planned_on',
          title: this.$t('CASE_TICKETS.TASKS.TABLE.PLANNED'),
          align: 'left',
          width: 120,
          sortBy: this.sortConfig.planned_on || '',
          renderBodyCell: ({ row }) =>
            row.planned_on ? (
              <span
                class={
                  plannedAfterDue(row.planned_on, row.due_at)
                    ? 'text-xs font-semibold text-amber-700 dark:text-amber-300'
                    : 'text-xs text-slate-600 dark:text-slate-300'
                }
              >
                {formatDay(row.planned_on)}
              </span>
            ) : (
              <span class="text-slate-300 dark:text-slate-600">—</span>
            ),
        },
        {
          // @tickets_cases — Estado y firma de completado en UNA columna: tener
          // "Estado: Concluida" al lado de la fecha decía dos veces lo mismo.
          //   pendiente → botón rojo "Completar" (el propio botón es el estado)
          //   concluida → "03/08/2026, 11:24" y debajo quién la cerró
          field: 'status',
          key: 'status',
          title: this.$t('CASE_TICKETS.TASKS.TABLE.STATUS'),
          align: 'left',
          width: 170,
          sortBy: this.sortConfig.status || '',
          renderBodyCell: ({ row }) => {
            // Una reunión no se "completa" desde aquí (eso vive en la ficha del
            // ticket): solo se lee su propio estado.
            if (row.item_type === 'meeting') {
              return (
                <span class={this.meetingStatusClass(row.status)}>
                  {this.meetingStatusLabel(row.status)}
                </span>
              );
            }
            if (row.status !== 'done') {
              // Ticket cerrado: no hay acción posible, pero el estado se sigue
              // leyendo (antes esta celda quedaba en blanco).
              if (this.ticketFrozen(row)) {
                return (
                  <span class="text-sm text-slate-600 dark:text-slate-300">
                    {this.statusLabel(row.status)}
                  </span>
                );
              }
              return (
                <woot-button
                  size="small"
                  class-names="!px-3.5"
                  variant="smooth"
                  color-scheme="alert"
                  icon="checkmark"
                  is-loading={this.completingId === row.id}
                  disabled={!!this.completingId}
                  title={this.$t('CASE_TICKETS.TASKS.COMPLETE_TITLE')}
                  onClick={() => this.complete(row)}
                >
                  {this.$t('CASE_TICKETS.TASKS.COMPLETE')}
                </woot-button>
              );
            }
            // Concluida sin firma (tareas anteriores a completed_at): no se
            // inventa fecha ni autor, pero sí se dice que está concluida.
            if (!row.completed_at) {
              return (
                <span class="text-sm text-green-600 dark:text-green-400">
                  {this.statusLabel(row.status)}
                </span>
              );
            }
            return (
              <div>
                <span class="text-xs text-green-600 dark:text-green-400">
                  {this.formatDate(row.completed_at)}
                </span>
                {row.completed_by ? (
                  <span class="block text-xs text-slate-400 dark:text-slate-500">
                    {row.completed_by.name}
                  </span>
                ) : null}
              </div>
            );
          },
        },
        // Acciones: los tres puntos al final, en una columna FIJA a la derecha. Una
        // tarea agendada no tiene menú aquí: sus acciones viven en la ficha del caso.
        {
          field: 'id',
          key: 'actions',
          title: '',
          // 56: el botón ⋮ (32) + el relleno de la celda; con 48 se cortaba.
          width: 56,
          fixed: 'right',
          align: 'center',
          renderBodyCell: ({ row }) =>
            this.ticketFrozen(row) || row.item_type === 'meeting' ? null : (
              <woot-button
                size="small"
                variant="clear"
                color-scheme="secondary"
                icon="more-vertical"
                title={this.$t('CASE_TICKETS.TASKS.ACTIONS')}
                onClick={e => this.openRowMenu(e, row)}
              />
            ),
        },
      ];
    },
    // Ancho total: la tabla se mueve de lado y la columna de acciones queda fija.
    tableWidth() {
      return this.columns.reduce((sum, c) => sum + (c.width || 0), 0);
    },
  },
  watch: {
    // Si elige a alguien con el aviso abierto, el aviso sobra.
    'form.assignee_id'(value) {
      if (value) this.askUnassigned = false;
    },
    // Si un agente guardado en las preferencias ya no existe (lo dieron de baja),
    // el select quedaría en blanco filtrando por un id fantasma: se limpia en
    // todas las pestañas.
    agents(list) {
      if (!list.length) return;
      const known = id =>
        id === '' || list.some(a => String(a.id) === String(id));
      let changed = false;
      QUICK_FILTERS.forEach(({ key: tab }) => {
        ['assignee_id', 'requester_id'].forEach(key => {
          if (known(this.tabFilters[tab][key])) return;
          this.tabFilters[tab][key] = '';
          changed = true;
        });
      });
      if (!changed) return;
      this.persistFilters();
      this.fetch();
    },
  },
  created() {
    // Antes del primer fetch, para que la bandeja abra ya con los filtros
    // que este agente dejó puestos la última vez.
    this.restoreFilters();
    // «Mi resumen» → «Ver todo» abre directo en una pestaña (?tab=my_day).
    const tab = this.withTabs ? this.startTab : (this.$route.query || {}).tab;
    if (this.embedded && !this.withTabs) this.quickFilter = 'my_day';
    else if (this.quickFilters.some(f => f.key === tab)) this.quickFilter = tab;
    if (!this.quickFilters.some(f => f.key === this.quickFilter)) {
      this.quickFilter = this.quickFilters[0]?.key || 'my_day';
    }
  },
  beforeDestroy() {
    this.$emitter.off('agendaChanged', this.fetch);
    this.$emitter.off('taskReportsChanged', this.fetch);
  },
  mounted() {
    this.$emitter.on('agendaChanged', this.fetch);
    this.$emitter.on('taskReportsChanged', this.fetch); // avance: su «Ver reportes (N)»
    this.$store.dispatch('agents/get');
    this.$store.dispatch('caseTickets/fetchTypes');
    this.$store.dispatch('caseTickets/fetchAiConfig'); // F4 — ¿IA «Plan de mi día»?
    this.fetch();
  },
  methods: {
    // ── Preferencias de filtros (por cuenta y agente) ──────────────
    prefsKey() {
      return `${FILTER_PREFS_KEY}::${this.$route.params.accountId}::${this.currentUserID}`;
    },
    restoreFilters() {
      const saved = LocalStorage.get(this.prefsKey());
      if (!saved || typeof saved !== 'object') return;
      if (QUICK_FILTERS.some(f => f.key === saved.quickFilter)) {
        this.quickFilter = saved.quickFilter;
      }
      // Cada pestaña recupera SUS filtros (`tabs`), no un juego compartido.
      const tabs = saved.tabs || {};
      QUICK_FILTERS.forEach(({ key: tab }) => {
        const savedTab = tabs[tab];
        if (!savedTab || typeof savedTab !== 'object') return;
        PERSISTED_FILTERS.forEach(key => {
          if (savedTab[key] !== undefined && savedTab[key] !== null) {
            this.tabFilters[tab][key] = savedTab[key];
          }
        });
      });
      // Mis tareas / Sin asignar no tienen filtro por responsable: el ámbito de
      // la pestaña ya lo fija.
      this.tabFilters.mine.assignee_id = '';
      this.tabFilters.unassigned.assignee_id = '';
      // Orden de la tabla: se recuerda igual que los filtros (es común a todas
      // las pestañas, porque describe la tabla y no el ámbito).
      if (SORTABLE_FIELDS.includes(saved.sortBy)) {
        this.sortBy = saved.sortBy;
        this.sortOrder = saved.sortOrder === 'desc' ? 'desc' : 'asc';
        this.sortConfig = { [this.sortBy]: this.sortOrder };
      }
    },
    persistFilters() {
      const tabs = {};
      QUICK_FILTERS.forEach(({ key: tab }) => {
        tabs[tab] = {};
        PERSISTED_FILTERS.forEach(key => {
          tabs[tab][key] = this.tabFilters[tab][key];
        });
      });
      // Incrustada en Mi resumen no cambia la pestaña que recuerda Agenda › Tareas.
      const saved = LocalStorage.get(this.prefsKey()) || {};
      LocalStorage.set(this.prefsKey(), {
        quickFilter:
          this.embedded && !this.withTabs
            ? saved.quickFilter
            : this.quickFilter,
        sortBy: this.sortBy,
        sortOrder: this.sortOrder,
        tabs,
      });
    },
    // Traduce ámbito (pestaña + dropdown de agente) a `assignee_id` del endpoint.
    resolveAssignee() {
      if (this.filters.assignee_id !== '') return this.filters.assignee_id;
      if (this.quickFilter === 'unassigned') return 'unassigned';
      if (this.quickFilter === 'mine') return this.currentUserID;
      return 'all';
    },
    buildParams() {
      // «Mi día»: el orden lo da el puntaje del servidor; solo aplican el tipo
      // y la búsqueda.
      if (this.isMyDay) {
        const p = {
          mode: 'my_day',
          assignee_id: this.viewingOthersDay
            ? this.myDayUserId
            : this.currentUserID,
          page: this.currentPage,
          day: localDay(), // F2 — el plan es del día LOCAL del agente
        };
        if (this.filters.case_type_id)
          p.case_type_id = this.filters.case_type_id;
        if (this.filters.q) p.q = this.filters.q;
        return p;
      }
      const p = { assignee_id: this.resolveAssignee(), page: this.currentPage };
      if (this.filters.status) p.status = this.filters.status;
      if (this.filters.case_type_id) p.case_type_id = this.filters.case_type_id;
      if (this.filters.requester_id) p.requester_id = this.filters.requester_id;
      if (this.filters.item_type) p.item_type = this.filters.item_type;
      if (this.filters.q) p.q = this.filters.q;
      if (this.filters.due) p.due = this.filters.due;
      if (this.filters.audience) p.audience = this.filters.audience;
      if (this.sortBy) {
        p.sort_by = this.sortBy;
        p.sort_order = this.sortOrder || 'asc';
      }
      return p;
    },
    async fetch() {
      // «Que se repiten» trae su propia lista.
      if (this.isRecurring) return;
      await this.$store.dispatch(
        'caseTickets/fetchMyTasks',
        this.buildParams()
      );
      // Si un borrado dejó la página actual vacía, retrocede para no ver un hueco.
      if (!this.tasks.length && this.currentPage > 1 && this.totalCount > 0) {
        this.currentPage = Math.max(
          1,
          Math.ceil(this.totalCount / this.perPage)
        );
        this.$store.dispatch('caseTickets/fetchMyTasks', this.buildParams());
      }
    },
    onQuickTabChange(index) {
      // Cambiar de pestaña cambia el juego de filtros activo (`filters` apunta
      // al de la pestaña): cada una conserva lo suyo.
      this.quickFilter = this.quickFilters[index].key;
      this.currentPage = 1;
      this.persistFilters();
      this.fetch();
    },
    onFilterChange() {
      this.currentPage = 1;
      this.persistFilters();
      this.fetch();
    },
    // Clic en el encabezado de una columna: VeTable manda { campo: 'asc'|'desc' }.
    onSortChange(params) {
      const field = Object.keys(params).find(k => params[k]);
      if (!field) return;
      this.sortBy = field;
      this.sortOrder = params[field];
      this.sortConfig = { [field]: params[field] };
      this.currentPage = 1;
      this.persistFilters();
      this.fetch();
    },
    onSearchInput() {
      clearTimeout(this.searchDebounce);
      this.searchDebounce = setTimeout(() => {
        this.currentPage = 1;
        this.fetch();
      }, 350);
    },
    clearSearch() {
      this.filters.q = '';
      this.currentPage = 1;
      this.fetch();
    },
    // Actualiza la tabla conservando filtros y página.
    refresh() {
      this.fetch();
    },
    changePage(page) {
      this.currentPage = page;
      this.fetch();
    },
    // ── Contexto / navegación ──────────────────────────────────────
    ticketFrozen(task) {
      const st = task.case_ticket && task.case_ticket.status;
      return st === 'closed' || st === 'cancelled';
    },
    openTicket(task) {
      if (!task.case_ticket) {
        this.openContact(task);
        return;
      }
      this.$router.push({
        name: 'gestorTickets_detail',
        params: { id: task.case_ticket.id },
      });
    },
    // Plan-Agenda — la tarea sin caso se guarda por la captura rápida.
    saveTask(task, data) {
      return task.case_ticket
        ? CaseTasksAPI.updateTask(task.case_ticket.id, task.id, data)
        : QuickTasksAPI.update(task.id, data);
    },
    // Avance: solo de una pendiente y no del cliente (esa la avanza él en su portal).
    canReportProgress(task) {
      return task.status === 'pending' && task.audience !== 'client';
    },
    menuHistory() {
      const task = this.rowMenu && this.rowMenu.row;
      this.closeRowMenu();
      if (task) this.historyTaskId = task.id;
    },
    // Los botones del historial hacen lo mismo que el menú de la fila. Agendar: con caso,
    // una sesión ligada (en el caso); sin caso, pasarla a la agenda.
    onHistoryAction({ kind, task }) {
      const row =
        this.tasks.find(t => t.id === task.id && t.item_type !== 'meeting') ||
        task;
      if (kind === 'progress') this.reportProgress(row);
      if (kind === 'note') this.addNoteForTask(row);
      if (kind === 'complete') this.complete(row);
      if (kind === 'schedule') this.scheduleFromHistory(row);
    },
    scheduleFromHistory(task) {
      if (!task.case_ticket) {
        this.scheduleError = '';
        this.scheduleTarget = task;
        return;
      }
      this.$router.push({
        name: 'gestorTickets_detail',
        params: { id: task.case_ticket.id },
        query: {
          tab: 'meetings',
          task: task.sequence,
          taskId: task.id,
          compose: '1',
        },
      });
    },
    menuReportProgress() {
      const task = this.rowMenu && this.rowMenu.row;
      this.closeRowMenu();
      if (task) this.reportProgress(task);
    },
    reportProgress(task) {
      this.$emitter.emit('topbar:reportProgress', {
        id: task.id,
        title: task.title,
        sequence: task.sequence,
        case_ticket_id: task.case_ticket?.id || null,
        case_folio: task.case_ticket?.folio || null,
      });
    },
    openContact(row) {
      if (!row.contact) return;
      this.$router.push({
        name: 'contact_profile_dashboard',
        params: { contactId: row.contact.id },
      });
    },
    // @tickets_cases — clic en una fila de reunión ("tarea agendada"): abre la
    // ficha del ticket directo en la pestaña Reuniones.
    // «Mi día» › Agenda de hoy: completar una cita con su reporte de cierre. Con caso va por
    // el caso (queda en su actividad); sin caso, por la Agenda.
    completeMeeting(meeting) {
      const { id, title } = meeting;
      this.askReport({ type: 'meeting', id, title, askAttendance: true }, r =>
        this.holdMeeting(meeting, r.status || 'held')
      );
    },
    async holdMeeting(meeting, status) {
      try {
        if (meeting.case_ticket) {
          await CaseMeetingsAPI.hold(
            meeting.case_ticket.id,
            meeting.id,
            status
          );
        } else {
          await AgendaItemsAPI.updateItem(meeting.id, { status });
        }
      } catch (e) {
        useAlert(
          e?.response?.data?.error ||
            this.$t('CASE_TICKETS.TASKS.COMPLETE_ERROR')
        );
      }
      this.fetch();
    },
    openMeetingTicket(meeting) {
      if (!meeting.case_ticket) {
        this.openContact(meeting);
        return;
      }
      this.$router.push({
        name: 'gestorTickets_detail',
        params: { id: meeting.case_ticket.id },
        query: { tab: 'meetings' },
      });
    },
    // ── Menú de acciones por fila: openRowMenu/closeRowMenu en rowMenuMixin ──
    menuAddNote() {
      const task = this.rowMenu && this.rowMenu.row;
      this.closeRowMenu();
      if (task) this.addNoteForTask(task);
    },
    menuDelete() {
      const task = this.rowMenu && this.rowMenu.row;
      this.closeRowMenu();
      if (task) this.remove(task);
    },
    // Pendiente se edita; concluida o cancelada solo se ve (para cambiarla, Reabrir).
    menuEdit() {
      const task = this.rowMenu && this.rowMenu.row;
      this.closeRowMenu();
      if (!task) return;
      if (task.status === 'pending') this.openEdit(task);
      else this.openView(task);
    },
    async menuReopen() {
      const task = this.rowMenu && this.rowMenu.row;
      this.closeRowMenu();
      if (!task) return;
      await this.saveTask(task, { status: 'pending' });
      this.fetch();
    },
    // Pasarla a la agenda: con día y hora sale de Tareas (o sesión ligada si no se puede).
    menuSchedule() {
      const task = this.rowMenu && this.rowMenu.row;
      this.closeRowMenu();
      if (!task) return;
      this.scheduleError = '';
      this.scheduleTarget = task;
    },
    async submitSchedule(data) {
      const task = this.scheduleTarget;
      this.scheduleBusy = true;
      this.scheduleError = '';
      try {
        const { data: res } = task.case_ticket
          ? await CaseTasksAPI.schedule(task.case_ticket.id, task.id, data)
          : await QuickTasksAPI.schedule(task.id, data);
        this.scheduleTarget = null;
        this.fetch();
        useAlert(
          this.$t(
            res.mode === 'linked'
              ? 'CONVERT_ITEM.LINKED'
              : 'CONVERT_ITEM.SCHEDULED',
            { title: res.meeting.title }
          )
        );
      } catch (e) {
        this.scheduleError = e.response?.data?.error || '';
      } finally {
        this.scheduleBusy = false;
      }
    },
    // Cancelar (ya no se va a hacer): con motivo y tiempo si ya se trabajó.
    menuCancelTask() {
      const task = this.rowMenu && this.rowMenu.row;
      this.closeRowMenu();
      if (task) this.openCancel(task);
    },
    openCancel(task) {
      this.cancelError = '';
      this.cancelTarget = task;
    },
    async submitCancel(reason) {
      const task = this.cancelTarget;
      this.cancelBusy = true;
      this.cancelError = '';
      try {
        if (task.case_ticket) {
          await CaseTasksAPI.cancelTask(task.case_ticket.id, task.id, reason);
        } else {
          await QuickTasksAPI.cancel(task.id, reason);
        }
        this.cancelTarget = null;
        this.fetch();
      } catch (e) {
        this.cancelError = e.response?.data?.error || '';
      } finally {
        this.cancelBusy = false;
      }
    },
    // @tickets_cases — abre el ticket y el modal de alta de nota atado a la tarea.
    addNoteForTask(task) {
      if (!task.case_ticket) return;
      this.$router.push({
        name: 'gestorTickets_detail',
        params: { id: task.case_ticket.id },
        query: {
          tab: 'notes',
          task: task.sequence,
          taskId: task.id,
          compose: '1',
        },
      });
    },
    priorityDot(priority) {
      return PRIORITY_DOT[priority] || 'bg-slate-400';
    },
    priorityLabel(key) {
      return this.priorityOptions[key] || key;
    },
    typeName(task) {
      return task.case_ticket && task.case_ticket.case_type
        ? task.case_ticket.case_type.name
        : '';
    },
    // @tickets_cases — la reunión no tiene "assignee", tiene "organizer" (quién
    // la organiza/tiene a su cargo) — mismo lugar en la fila que el responsable.
    assigneeName(row) {
      const person = row.assignee || row.organizer;
      return person ? person.name : '';
    },
    requesterName(task) {
      return task.requester ? task.requester.name : '';
    },
    statusLabel(status) {
      if (status === 'cancelled') {
        return this.$t('CASE_TICKETS.TASKS.STATUS.CANCELLED');
      }
      return status === 'done'
        ? this.$t('CASE_TICKETS.TASKS.STATUS.DONE')
        : this.$t('CASE_TICKETS.TASKS.STATUS.PENDING');
    },
    // Estado de una reunión (scheduled/held/no_show/cancelled/rescheduled),
    // reutilizando las etiquetas ya existentes en la pestaña Reuniones.
    meetingStatusLabel(status) {
      return this.$t(`CASE_TICKETS.MEETINGS.STATUS.${status.toUpperCase()}`);
    },
    meetingStatusClass(status) {
      if (status === 'held') {
        return 'text-sm text-green-600 dark:text-green-400';
      }
      if (['cancelled', 'no_show'].includes(status)) {
        return 'text-sm text-slate-400 dark:text-slate-500';
      }
      return 'text-sm text-slate-600 dark:text-slate-300'; // scheduled / rescheduled
    },
    // "Vence" para una tarea es `due_at`; para una reunión es cuándo empieza.
    dueDate(row) {
      return row.item_type === 'meeting' ? row.starts_at : row.due_at;
    },
    isOverdue(row) {
      const due = this.dueDate(row);
      if (!due || new Date(due) >= new Date()) return false;

      return row.item_type === 'meeting'
        ? row.status === 'scheduled'
        : row.status === 'pending';
    },
    // Color del folio del ticket por SLA (verde a tiempo, ámbar en riesgo, rojo vencido).
    slaTextColor(sla) {
      return (
        {
          on_time: 'text-green-600 dark:text-green-400',
          at_risk: 'text-yellow-600 dark:text-yellow-400',
          overdue: 'text-red-600 dark:text-red-400',
        }[sla] || 'text-woot-600 dark:text-woot-400'
      );
    },
    // Folio: T001… para tareas (relleno a 3 dígitos, como dentro del ticket);
    // R001… para reuniones — el backend ya lo da armado (`meeting_json.folio`).
    seqLabel(row) {
      if (row.item_type === 'meeting') return row.folio || '';
      if (!row.sequence) return '';
      return `T${String(row.sequence).padStart(3, '0')}`;
    },
    // Color del folio por estado (tonos claros): verde concluida/realizada, rojo
    // atrasada, gris cancelada/no asistió, azul en tiempo.
    seqClass(row) {
      if (row.item_type === 'meeting') {
        if (row.status === 'held') return 'text-green-400 dark:text-green-300';
        if (['cancelled', 'no_show'].includes(row.status)) {
          return 'text-slate-400 dark:text-slate-500';
        }
        if (this.isOverdue(row)) return 'text-red-400 dark:text-red-300';
        return 'text-woot-400 dark:text-woot-300';
      }
      if (row.status === 'done') return 'text-green-400 dark:text-green-300';
      if (this.isOverdue(row)) return 'text-red-400 dark:text-red-300';
      return 'text-woot-400 dark:text-woot-300';
    },
    // ── Modal de edición ───────────────────────────────────────────
    openEdit(task) {
      this.editingTask = task;
      this.viewing = false;
      this.askUnassigned = false;
      this.unassignedOk = false;
      this.loadForm(task);
      this.resetAi();
      this.showModal = true;
      this.$nextTick(() => this.$refs.titleInput?.focus());
    },
    openView(task) {
      this.editingTask = task;
      this.viewing = true;
      this.loadForm(task);
      this.resetAi();
      this.showModal = true;
    },
    loadForm(task) {
      this.linkCase = {
        open: false,
        q: '',
        results: [],
        loading: false,
        picked: null,
      };
      this.form = {
        title: task.title || '',
        description: task.description || '',
        assignee_id: task.assignee_id || '',
        due_at: dueDateInput(task.due_at),
        status: task.status || 'pending',
        priority: task.priority || 'medium',
        estimated_minutes: task.estimated_minutes || '',
        planned_on: task.planned_on || '',
        // Con solicitante: se muestra fijo. Sin solicitante (tarea antigua): la
        // lista queda editable para asignarlo y guardarlo.
        requester_name: (task.requester && task.requester.name) || '',
        requester_id: task.requester_id || '',
        requester_locked: !!task.requester,
      };
    },
    // Ligar a un caso: primero los abiertos de su contacto u organización; con texto, busca en todos.
    openLinkCase() {
      this.linkCase.open = true;
      this.searchCases();
    },
    async searchCases() {
      const task = this.editingTask;
      const q = this.linkCase.q.trim();
      const params = q
        ? { q }
        : {
            contact_id: task.contact?.id,
            organization_id: task.organization?.id,
          };
      if (!q && !params.contact_id && !params.organization_id) {
        this.linkCase.results = [];
        return;
      }
      this.linkCase.loading = true;
      try {
        const { data } = await AgendaItemsAPI.cases(params);
        if (q === this.linkCase.q.trim()) this.linkCase.results = data.cases;
      } catch (e) {
        this.linkCase.results = [];
      } finally {
        this.linkCase.loading = false;
      }
    },
    onCaseQuery() {
      clearTimeout(this.caseSearchTimer);
      this.caseSearchTimer = setTimeout(() => this.searchCases(), 300);
    },
    pickCase(item) {
      this.linkCase.picked = item;
      this.linkCase.open = false;
    },
    // Completa la tarea desde la fila, sin abrir el modal. La firma (fecha +
    // quién) la deriva el backend del cambio de estado.
    complete(task) {
      if (this.completingId) return;
      // Las del cliente no llevan reporte (lo hace el cliente en su portal).
      if (task.report_required === false) {
        this.finishComplete(task);
        return;
      }
      this.askReport({ type: 'task', id: task.id, title: task.title }, () =>
        this.finishComplete(task)
      );
    },
    async finishComplete(task) {
      this.completingId = task.id;
      try {
        await this.saveTask(task, { status: 'done' });
        this.$emitter.emit('caseToastMessage', {
          message: this.$t('CASE_TICKETS.TASKS.TOAST_COMPLETED', {
            task: task.title,
          }),
          icon: 'checkmark',
        });
        this.fetch();
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.TASKS.COMPLETE_ERROR'),
        });
        return false; // el reporte ya está mandado: al reintentar no se vuelve a pedir
      } finally {
        this.completingId = null;
      }
      return true;
    },
    // Sin responsable: confirmar antes de guardar. Solo al quedarse sin nadie (si ya no
    // tenía, no vuelve a preguntar) y nunca en las del cliente (esas las hace el cliente).
    needsAssigneeConfirm(previousAssigneeId, wasExisting) {
      if (this.unassignedOk || this.form.assignee_id) return false;
      if (this.form.audience === 'client') return false;
      return !wasExisting || !!previousAssigneeId;
    },
    chooseAssignee() {
      this.askUnassigned = false;
      this.$nextTick(() => this.$refs.assigneeSelect?.focus());
    },
    saveUnassigned() {
      this.askUnassigned = false;
      this.unassignedOk = true;
      this.submitForm();
    },
    async submitForm(reported = false) {
      const title = this.form.title.trim();
      if (!title || this.isSaving || !this.editingTask) return false;
      // Concluirla desde el formulario también pide el reporte.
      // La confirmación de «sin responsable» vive dentro del formulario: va antes
      // del reporte, que se pide con el formulario ya cerrado.
      if (this.needsAssigneeConfirm(this.editingTask.assignee_id, true)) {
        this.askUnassigned = true;
        return false;
      }
      const { status, id, report_required: required } = this.editingTask;
      const concludes = this.form.status === 'done' && status !== 'done';
      if (concludes && required !== false && !reported) {
        // Se cierra el formulario para que el reporte quede a la vista; editingTask y
        // form se quedan para guardar al mandarlo. Si se cancela, vuelve a abrirse.
        this.showModal = false;
        this.reportFromForm = true;
        this.askReport({ type: 'task', id, title }, () => {
          this.reportFromForm = false;
          return this.submitForm(true);
        });
        return false;
      }
      const payload = {
        title,
        description: this.form.description.trim(),
        assignee_id: this.form.assignee_id || '',
        due_at: dueToIso(this.form.due_at),
        status: this.form.status || 'pending',
        priority: this.form.priority || 'medium',
        estimated_minutes: this.form.estimated_minutes || null,
        planned_on: this.form.planned_on || null,
      };
      // Solicitante editable (tarea sin solicitante previo): se manda para fijarlo.
      if (!this.form.requester_locked) {
        payload.requester_id = this.form.requester_id || '';
      }
      this.isSaving = true;
      try {
        await this.saveTask(this.editingTask, payload);
        // Ligarla al caso elegido: desde ahí vive en el caso.
        if (this.canLinkCase && this.linkCase.picked) {
          await QuickTasksAPI.linkCase(
            this.editingTask.id,
            this.linkCase.picked.id
          );
        }
        this.showModal = false;
        this.fetch();
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.TASKS.INBOX.SAVE_ERROR'),
        });
        // Concluir tras el reporte: el formulario estaba cerrado; vuelve con lo escrito.
        if (reported) this.showModal = true;
        return false; // el reporte ya está mandado: al reintentar no se vuelve a pedir
      } finally {
        this.isSaving = false;
      }
      return true;
    },
    // Cerrar el reporte sin mandarlo: si venía del formulario, el formulario regresa.
    closeReport() {
      this.cancelReport();
      if (this.reportFromForm && this.editingTask) this.showModal = true;
      this.reportFromForm = false;
    },
    // ── Borrado ────────────────────────────────────────────────────
    remove(task) {
      this.pendingDelete = task;
      this.showDeleteConfirm = true;
    },
    closeDeleteConfirm() {
      this.showDeleteConfirm = false;
      this.pendingDelete = null;
    },
    async confirmRemove() {
      const task = this.pendingDelete;
      if (!task) return;
      this.showDeleteConfirm = false;
      try {
        if (task.case_ticket) {
          await CaseTasksAPI.deleteTask(task.case_ticket.id, task.id);
        } else {
          await QuickTasksAPI.delete(task.id);
        }
        this.$emitter.emit('caseToastMessage', {
          message: this.$t('CASE_TICKETS.TASKS.TOAST_DELETED', {
            task: task.title,
          }),
          icon: 'delete',
          variant: 'danger',
        });
        this.fetch();
      } catch (e) {
        // Ya no se puede borrar (no la creó, o pasaron 24 h): se cancela con su motivo.
        if (e.response?.data?.cancel_instead) {
          useAlert(this.$t('CANCEL_ITEM.DELETE_RESTRICTED'));
          if (task.status === 'pending') this.openCancel(task);
        } else {
          this.$emitter.emit('newToastMessage', {
            message: this.$t('CASE_TICKETS.TASKS.INBOX.DELETE_ERROR'),
          });
        }
      } finally {
        this.pendingDelete = null;
      }
    },
    // ── Utilidades de formato ──────────────────────────────────────
    plainPreview(text) {
      if (!text) return '';
      const tmp = document.createElement('div');
      tmp.innerHTML = this.formatMarkdown(text);
      return (tmp.textContent || '').replace(/\s+/g, ' ').trim();
    },
    formatMarkdown(text) {
      if (!text) return '';
      return new MessageFormatter(text).formattedMessage;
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
    toInputDate(iso) {
      if (!iso) return '';
      const d = new Date(iso);
      const pad = n => String(n).padStart(2, '0');
      return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(
        d.getDate()
      )}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
    },
    // Inversa de toInputDate: el input datetime-local da hora LOCAL sin zona; si
    // se manda tal cual, Rails la castea como UTC y el vencimiento se corre.
    toIsoUtc(local) {
      if (!local) return null;
      const d = new Date(local);
      return Number.isNaN(d.getTime()) ? null : d.toISOString();
    },
    minutesLabel(value) {
      return formatMinutes(value);
    },
    // Plan-Bandeja-Prioridad F2 — guarda el orden propio del día (la vista ya
    // lo muestra; si falla, se recarga lo que quedó en el servidor).
    async savePlan(taskIds) {
      if (this.viewingOthersDay) return; // el plan es de esa persona
      try {
        await CaseTasksAPI.saveMyDayPlan(localDay(), taskIds);
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.TASKS.MY_DAY.PLAN_ERROR'),
        });
      }
      this.fetch();
    },
    // «Posponer a mañana»: la programa para mañana (sale sola del orden de hoy).
    // El vencimiento NO se toca: es el compromiso, no la planeación.
    async postpone(task) {
      try {
        await this.saveTask(task, { planned_on: addDays(localDay(), 1) });
        this.$emitter.emit('caseToastMessage', {
          message: this.$t('CASE_TICKETS.TASKS.MY_DAY.POSTPONED', {
            task: task.title,
          }),
          icon: 'snooze',
        });
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.TASKS.INBOX.SAVE_ERROR'),
        });
      }
      this.fetch();
    },
    // «Mi día» — abrir la tarea: editar, o ver si el caso está cerrado.
    openFromMyDay(row) {
      if (this.ticketFrozen(row)) this.openView(row);
      else this.openEdit(row);
    },
    quickTabLabel(key) {
      return this.$t(`CASE_TICKETS.TASKS.INBOX.TABS.${key}`);
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 w-full h-full overflow-hidden bg-slate-25 dark:bg-slate-900"
  >
    <!-- Header + filtros -->
    <div
      class="flex flex-col flex-shrink-0 gap-3 px-6 py-4 bg-white border-b dark:bg-slate-900 border-slate-50 dark:border-slate-800/50"
    >
      <div v-if="!embedded" class="flex items-center justify-between gap-2">
        <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
          {{ $t('CASE_TICKETS.TASKS.INBOX.TITLE') }}
        </h1>
        <woot-button size="small" icon="add" @click="showQuickTask = true">
          {{ $t('QUICK_ACTIONS.TASK.TITLE') }}
        </woot-button>
      </div>
      <QuickTaskModal :show="showQuickTask" @close="showQuickTask = false" />
      <TaskHistoryModal
        v-if="historyTaskId"
        show
        :task-id="historyTaskId"
        :actions="['progress', 'note', 'schedule', 'complete']"
        @close="historyTaskId = null"
        @action="onHistoryAction"
      />

      <!-- Pestañas a la izquierda y el buscador a la derecha, en un renglón. -->
      <div
        v-if="!searchInFilters"
        class="flex flex-wrap items-end gap-x-4 gap-y-2"
        :class="withTabs ? 'justify-start' : 'justify-between'"
      >
        <woot-tabs
          v-if="!embedded || withTabs"
          class="min-w-0"
          :index="activeQuickTabIndex"
          @change="onQuickTabChange"
        >
          <woot-tabs-item
            v-for="(f, i) in quickFilters"
            :key="f.key"
            :index="i"
            :name="quickTabLabel(f.key)"
            :show-badge="false"
          />
        </woot-tabs>
        <div v-if="!searchInFilters" class="relative w-full mb-1 sm:w-72">
          <fluent-icon
            icon="search"
            size="16"
            class="absolute -translate-y-1/2 left-3 top-1/2 text-slate-400 dark:text-slate-500"
          />
          <input
            v-model="filters.q"
            type="text"
            class="w-full !pl-9 !pr-9 !mb-0 text-sm"
            :placeholder="$t('CASE_TICKETS.TASKS.INBOX.SEARCH_PLACEHOLDER')"
            @input="onSearchInput"
          />
          <button
            v-if="filters.q"
            type="button"
            class="absolute -translate-y-1/2 right-3 top-1/2 text-slate-400 hover:text-slate-600 dark:hover:text-slate-200"
            @click="clearSearch"
          >
            <fluent-icon icon="dismiss" size="14" />
          </button>
        </div>
      </div>

      <!-- Filtros a todo lo ancho (el buscador subió al renglón de las pestañas). -->
      <div v-if="!isRecurring">
        <div class="flex flex-wrap items-center gap-2">
          <!-- Mi día en Mi resumen (sin pestañas): el buscador va en el renglón de los filtros. -->
          <div v-if="searchInFilters" class="relative w-full sm:w-64">
            <fluent-icon
              icon="search"
              size="16"
              class="absolute -translate-y-1/2 left-3 top-1/2 text-slate-400 dark:text-slate-500"
            />
            <input
              v-model="filters.q"
              type="text"
              class="w-full !pl-9 !pr-9 !mb-0 text-sm"
              :placeholder="$t('CASE_TICKETS.TASKS.INBOX.SEARCH_PLACEHOLDER')"
              @input="onSearchInput"
            />
            <button
              v-if="filters.q"
              type="button"
              class="absolute -translate-y-1/2 right-3 top-1/2 text-slate-400 hover:text-slate-600 dark:hover:text-slate-200"
              @click="clearSearch"
            >
              <fluent-icon icon="dismiss" size="14" />
            </button>
          </div>
          <!-- «Día de»: Administrador/Supervisor ven el «Mi día» de otra persona. -->
          <label
            v-if="isMyDay && canSeeOthersDay"
            class="flex items-center gap-2 !mb-0 text-sm text-slate-600 dark:text-slate-300"
          >
            {{ $t('CASE_TICKETS.TASKS.MY_DAY.DAY_OF') }}
            <select
              v-model="myDayUserId"
              class="!mb-0 text-sm w-40"
              data-test="my-day-user"
              @change="onFilterChange"
            >
              <option value="">
                {{ $t('CASE_TICKETS.TASKS.MY_DAY.DAY_OF_ME') }}
              </option>
              <option
                v-for="a in agents.filter(x => x.id !== currentUserID)"
                :key="a.id"
                :value="a.id"
              >
                {{ a.name }}
              </option>
            </select>
          </label>
          <select
            v-if="!isMyDay"
            v-model="filters.status"
            class="!mb-0 text-sm w-40"
            @change="onFilterChange"
          >
            <option value="pending">
              {{ $t('CASE_TICKETS.TASKS.INBOX.STATUS.PENDING') }}
            </option>
            <option value="done">
              {{ $t('CASE_TICKETS.TASKS.INBOX.STATUS.DONE') }}
            </option>
            <option value="all">
              {{ $t('CASE_TICKETS.TASKS.INBOX.STATUS.ALL') }}
            </option>
          </select>
          <select
            v-if="!isMyDay"
            v-model="filters.item_type"
            class="!mb-0 text-sm w-40"
            @change="onFilterChange"
          >
            <option value="">
              {{ $t('CASE_TICKETS.TASKS.INBOX.ITEM_TYPE.ALL') }}
            </option>
            <option value="task">
              {{ $t('CASE_TICKETS.TASKS.INBOX.ITEM_TYPE.TASK') }}
            </option>
            <option value="meeting">
              {{ $t('CASE_TICKETS.TASKS.INBOX.ITEM_TYPE.MEETING') }}
            </option>
          </select>
          <select
            v-model="filters.case_type_id"
            class="!mb-0 text-sm w-40"
            @change="onFilterChange"
          >
            <option value="">
              {{ $t('CASE_TICKETS.TASKS.INBOX.ALL_TYPES') }}
            </option>
            <option v-for="t in types" :key="t.id" :value="t.id">
              {{ t.name }}
            </option>
          </select>
          <!-- Quién la hace: las del cliente no tienen responsable; «mías» son las de mis casos -->
          <select
            v-if="!isMyDay"
            v-model="filters.audience"
            class="!mb-0 text-sm w-40"
            @change="onFilterChange"
          >
            <option value="">
              {{ $t('CASE_TICKETS.TASKS.INBOX.AUDIENCE.ANY') }}
            </option>
            <option value="ours">
              {{ $t('CASE_TICKETS.TASKS.INBOX.AUDIENCE.OURS') }}
            </option>
            <option value="client">
              {{ $t('CASE_TICKETS.TASKS.INBOX.AUDIENCE.CLIENT') }}
            </option>
          </select>
          <select
            v-if="!isMyDay"
            v-model="filters.due"
            class="!mb-0 text-sm w-40"
            @change="onFilterChange"
          >
            <option value="">
              {{ $t('CASE_TICKETS.TASKS.INBOX.DUE.ANY') }}
            </option>
            <option value="overdue">
              {{ $t('CASE_TICKETS.TASKS.INBOX.DUE.OVERDUE') }}
            </option>
            <option value="today">
              {{ $t('CASE_TICKETS.TASKS.INBOX.DUE.TODAY') }}
            </option>
            <option value="week">
              {{ $t('CASE_TICKETS.TASKS.INBOX.DUE.WEEK') }}
            </option>
          </select>
          <select
            v-if="!isMyDay"
            v-model="filters.requester_id"
            class="!mb-0 text-sm w-40"
            @change="onFilterChange"
          >
            <option value="">
              {{ $t('CASE_TICKETS.TASKS.INBOX.ALL_REQUESTERS') }}
            </option>
            <option v-for="a in agents" :key="a.id" :value="a.id">
              {{ a.name }}
            </option>
          </select>
          <select
            v-if="showAssigneeFilter"
            v-model="filters.assignee_id"
            class="!mb-0 text-sm w-40"
            @change="onFilterChange"
          >
            <option value="">
              {{ $t('CASE_TICKETS.TASKS.INBOX.ALL_ASSIGNEES') }}
            </option>
            <option v-for="a in agents" :key="a.id" :value="a.id">
              {{ a.name }}
            </option>
          </select>
          <!-- Recarga la página actual sin tocar los filtros (tareas que otro
             agente creó o completó mientras tenías la bandeja abierta). Solo el ícono. -->
          <woot-button
            size="small"
            variant="smooth"
            color-scheme="secondary"
            icon="arrow-clockwise"
            :is-loading="isFetching"
            :title="$t('CASE_TICKETS.TASKS.INBOX.REFRESH')"
            :aria-label="$t('CASE_TICKETS.TASKS.INBOX.REFRESH')"
            data-test="tasks-refresh"
            @click="refresh"
          />
        </div>
      </div>
    </div>

    <!-- «Que se repiten»: la lista de tareas fijas, con su botón y Mías/Todas. -->
    <RecurringTasks v-if="isRecurring" embedded :search="filters.q" />
    <!-- Loading inicial -->
    <div
      v-else-if="isFetching && !tasks.length"
      class="flex items-center justify-center flex-1 text-slate-400"
    >
      {{ $t('CASE_TICKETS.LIST.LOADING') }}
    </div>
    <!-- Plan-Bandeja-Prioridad F1 — «Mi día»: orden sugerido + agenda de hoy. -->
    <template v-else-if="isMyDay">
      <MyDay
        :rows="tasks"
        :meta="meta"
        :page="currentPage"
        :per-page="perPage"
        :completing-id="completingId"
        :ai-enabled="dayPlanAi && !viewingOthersDay"
        :viewing-user="myDayUser"
        @openTask="openFromMyDay"
        @openTicket="openTicket"
        @openMeeting="openMeetingTicket"
        @completeMeeting="completeMeeting"
        @complete="complete"
        @history="r => (historyTaskId = r.id)"
        @plan="savePlan"
        @postpone="postpone"
      />
      <div
        v-if="totalCount > perPage"
        class="flex-shrink-0 bg-white border-t dark:bg-slate-900 border-slate-50 dark:border-slate-800/50"
      >
        <TableFooter
          :current-page="currentPage"
          :total-count="totalCount"
          :page-size="perPage"
          @pageChange="changePage"
        />
      </div>
    </template>
    <!-- Empty state -->
    <div
      v-else-if="!tasks.length"
      class="flex flex-col items-center justify-center flex-1 gap-3 text-slate-400 dark:text-slate-500"
    >
      <fluent-icon icon="checkmark-circle" size="36" />
      <p>{{ $t('CASE_TICKETS.TASKS.INBOX.EMPTY') }}</p>
    </div>

    <!-- Tabla + paginación -->
    <template v-else>
      <div class="flex-1 min-h-0 px-6 py-4 tasks-inbox-table-wrap">
        <VeTable
          fixed-header
          max-height="100%"
          row-key-field-name="_row_key"
          :scroll-width="tableWidth"
          :columns="columns"
          :table-data="tableRows"
          :border-around="false"
          :sort-option="sortOption"
          :event-custom-option="eventCustomOption"
        />
      </div>
      <div
        class="flex-shrink-0 bg-white border-t dark:bg-slate-900 border-slate-50 dark:border-slate-800/50"
      >
        <TableFooter
          :current-page="currentPage"
          :total-count="totalCount"
          :page-size="perPage"
          @pageChange="changePage"
        />
      </div>
    </template>

    <!-- Modal de edición / lectura -->
    <woot-modal
      v-if="showModal"
      :show="showModal"
      :on-close="() => (showModal = false)"
      :close-on-backdrop-click="false"
      size="medium"
    >
      <!-- El modal no scrollea: el alto lo absorbe el editor de la descripción
           (alto fijo con su propio scroll). -->
      <div class="flex flex-col h-auto overflow-visible">
        <woot-modal-header
          :header-title="
            viewing
              ? $t('CASE_TICKETS.TASKS.MODAL.VIEW_TITLE')
              : $t('CASE_TICKETS.TASKS.MODAL.EDIT_TITLE')
          "
          :header-content="
            editingTask && editingTask.case_ticket
              ? editingTask.case_ticket.folio
              : ''
          "
        />

        <form
          class="task-form flex flex-col self-stretch w-full gap-2.5 pb-6"
          @submit.prevent="submitForm()"
        >
          <label class="block">
            <span class="field-label">{{
              $t('CASE_TICKETS.TASKS.MODAL.TITLE_LABEL')
            }}</span>
            <input
              ref="titleInput"
              v-model="form.title"
              type="text"
              maxlength="255"
              :readonly="viewing"
              class="read-only:opacity-70 read-only:cursor-default"
              :placeholder="$t('CASE_TICKETS.TASKS.ADD_PLACEHOLDER')"
            />
          </label>

          <!-- Tarea sin caso: ligarla a uno abierto (se liga al guardar). -->
          <div
            v-if="canLinkCase"
            class="flex flex-col gap-2 p-2.5 rounded-lg bg-slate-50 dark:bg-slate-800"
            data-test="task-link-case"
          >
            <div class="flex items-center justify-between gap-2">
              <span class="text-sm text-slate-700 dark:text-slate-200">
                <template v-if="linkCase.picked">
                  {{
                    $t('CASE_TICKETS.TASKS.MODAL.LINK_CASE.PICKED', {
                      folio: linkCase.picked.folio,
                      title: linkCase.picked.title,
                    })
                  }}
                </template>
                <template v-else>
                  {{ $t('CASE_TICKETS.TASKS.MODAL.LINK_CASE.NONE') }}
                </template>
              </span>
              <div class="flex gap-1">
                <woot-button
                  v-if="linkCase.picked"
                  size="tiny"
                  variant="clear"
                  color-scheme="secondary"
                  type="button"
                  @click="linkCase.picked = null"
                >
                  {{ $t('CASE_TICKETS.TASKS.MODAL.LINK_CASE.REMOVE') }}
                </woot-button>
                <woot-button
                  v-if="!linkCase.open"
                  size="tiny"
                  variant="smooth"
                  color-scheme="secondary"
                  icon="link"
                  type="button"
                  data-test="task-link-case-open"
                  @click="openLinkCase"
                >
                  {{
                    linkCase.picked
                      ? $t('CASE_TICKETS.TASKS.MODAL.LINK_CASE.CHANGE')
                      : $t('CASE_TICKETS.TASKS.MODAL.LINK_CASE.BUTTON')
                  }}
                </woot-button>
              </div>
            </div>
            <template v-if="linkCase.open">
              <input
                v-model="linkCase.q"
                type="text"
                class="!mb-0"
                data-test="task-link-case-search"
                :placeholder="$t('CASE_TICKETS.TASKS.MODAL.LINK_CASE.SEARCH')"
                @input="onCaseQuery"
              />
              <p
                v-if="linkCase.loading"
                class="m-0 text-xs text-slate-500 dark:text-slate-400"
              >
                {{ $t('CASE_TICKETS.TASKS.MODAL.LINK_CASE.LOADING') }}
              </p>
              <p
                v-else-if="!linkCase.results.length"
                class="m-0 text-xs text-slate-500 dark:text-slate-400"
              >
                {{
                  linkCase.q.trim()
                    ? $t('CASE_TICKETS.TASKS.MODAL.LINK_CASE.EMPTY')
                    : $t('CASE_TICKETS.TASKS.MODAL.LINK_CASE.HINT')
                }}
              </p>
              <ul v-else class="m-0 p-0 list-none max-h-40 overflow-y-auto">
                <li v-for="item in linkCase.results" :key="item.id">
                  <button
                    type="button"
                    class="w-full px-2 py-1.5 text-left text-sm rounded hover:bg-white dark:hover:bg-slate-700 text-slate-700 dark:text-slate-200"
                    @click="pickCase(item)"
                  >
                    <span class="font-medium">{{ item.folio }}</span>
                    · {{ item.title }}
                  </button>
                </li>
              </ul>
              <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
                {{ $t('CASE_TICKETS.TASKS.MODAL.LINK_CASE.NOTE') }}
              </p>
            </template>
          </div>

          <!-- Solicitante + Responsable (editable). El solicitante es fijo si la
               tarea ya lo tiene; si no (tarea antigua), se elige de la lista. -->
          <div class="grid grid-cols-2 gap-3">
            <label class="block">
              <span class="field-label">{{
                $t('CASE_TICKETS.TASKS.MODAL.REQUESTER_LABEL')
              }}</span>
              <input
                v-if="form.requester_locked"
                :value="form.requester_name"
                type="text"
                readonly
                class="opacity-70 cursor-default"
              />
              <select v-else v-model="form.requester_id" :disabled="viewing">
                <option value="">
                  {{ $t('CASE_TICKETS.TASKS.UNASSIGNED') }}
                </option>
                <option v-for="a in agents" :key="a.id" :value="a.id">
                  {{ a.name }}
                </option>
              </select>
            </label>

            <label class="block">
              <span class="field-label">{{
                $t('CASE_TICKETS.TASKS.MODAL.ASSIGNEE_LABEL')
              }}</span>
              <select
                ref="assigneeSelect"
                v-model="form.assignee_id"
                :disabled="viewing"
              >
                <option value="">
                  {{ $t('CASE_TICKETS.TASKS.UNASSIGNED') }}
                </option>
                <option v-for="a in agents" :key="a.id" :value="a.id">
                  {{ a.name }}
                </option>
              </select>
            </label>
          </div>

          <!-- Contenedor <div>, NO <label>: el editor lleva un <input type=file>
               oculto y un <label> reenviaría el click a "adjuntar archivo". -->
          <div class="block">
            <span class="field-label">{{
              $t('CASE_TICKETS.TASKS.MODAL.DESCRIPTION_LABEL')
            }}</span>
            <div v-if="!viewing" class="editor-wrap">
              <WootMessageEditor
                v-model="form.description"
                class="message-editor"
                :enable-suggestions="false"
                :enable-canned-responses="false"
                :focus-on-mount="false"
                :placeholder="
                  $t('CASE_TICKETS.TASKS.MODAL.DESCRIPTION_PLACEHOLDER')
                "
              />
            </div>
            <div
              v-else
              class="p-2 text-sm border rounded-md prose-note border-slate-200 dark:border-slate-600 text-slate-700 dark:text-slate-100"
              v-html="formatMarkdown(form.description) || '—'"
            />

            <!-- Escritura asistida por IA (mixin caseAiWriter). -->
            <div
              v-if="!viewing && aiEnabled"
              class="flex flex-wrap items-center gap-2 mt-1"
            >
              <woot-button
                type="button"
                size="tiny"
                variant="smooth"
                color-scheme="secondary"
                icon="wand"
                :is-loading="aiLoading === 'fix_spelling_grammar'"
                :disabled="!form.description.trim() || !!aiLoading"
                @click="aiImprove('fix_spelling_grammar')"
              >
                {{ $t('CASE_TICKETS.AI.FIX') }}
              </woot-button>
              <woot-button
                type="button"
                size="tiny"
                variant="smooth"
                color-scheme="secondary"
                icon="wand"
                :is-loading="aiLoading === 'rephrase'"
                :disabled="!form.description.trim() || !!aiLoading"
                @click="aiImprove('rephrase')"
              >
                {{ $t('CASE_TICKETS.AI.IMPROVE') }}
              </woot-button>
              <woot-button
                v-if="canRevertAi"
                type="button"
                size="tiny"
                variant="clear"
                color-scheme="secondary"
                icon="arrow-undo"
                :disabled="!!aiLoading"
                @click="aiRevert"
              >
                {{ $t('CASE_TICKETS.AI.REVERT') }}
              </woot-button>
            </div>
          </div>

          <!-- Debajo de la descripción: vencimiento, prioridad y estado. El
               estado también se cambia desde la fila con "Completar"; aquí
               además se puede reabrir la tarea. Prioridad propia (no heredada). -->
          <div class="grid grid-cols-5 gap-3">
            <label class="block">
              <span class="field-label">{{
                $t('CASE_TICKETS.TASKS.MODAL.DUE_LABEL')
              }}</span>
              <input v-model="form.due_at" type="date" :readonly="viewing" />
            </label>

            <!-- Plan-Bandeja-Prioridad — cuándo PIENSA hacerla quien la hace
                 (distinto del vencimiento). Hoy = entra a su «Mi día». -->
            <label class="block">
              <span class="field-label">{{
                $t('CASE_TICKETS.TASKS.MODAL.PLANNED_LABEL')
              }}</span>
              <input
                v-model="form.planned_on"
                type="date"
                :readonly="viewing"
              />
              <span
                v-if="plannedLate"
                class="block mt-1 text-xs text-amber-700 dark:text-amber-300"
              >
                {{ $t('CASE_TICKETS.TASKS.MODAL.PLANNED_AFTER_DUE') }}
              </span>
            </label>

            <label class="block">
              <span class="field-label">{{
                $t('CASE_TICKETS.TASKS.MODAL.PRIORITY_LABEL')
              }}</span>
              <select v-model="form.priority" :disabled="viewing">
                <option
                  v-for="(label, key) in priorityOptions"
                  :key="key"
                  :value="key"
                >
                  {{ label }}
                </option>
              </select>
            </label>

            <!-- Plan-Bandeja-Prioridad F1 — suma a la carga de «Mi día». -->
            <label class="block">
              <span class="field-label">{{
                $t('CASE_TICKETS.TASKS.MODAL.ESTIMATE_LABEL')
              }}</span>
              <select v-model="form.estimated_minutes" :disabled="viewing">
                <option value="">
                  {{ $t('CASE_TICKETS.TASKS.MODAL.ESTIMATE_NONE') }}
                </option>
                <option v-for="m in estimateOptions" :key="m" :value="m">
                  {{ minutesLabel(m) }}
                </option>
              </select>
            </label>

            <label class="block">
              <span class="field-label">{{
                $t('CASE_TICKETS.TASKS.MODAL.STATUS_LABEL')
              }}</span>
              <select v-model="form.status" :disabled="viewing">
                <option value="pending">
                  {{ $t('CASE_TICKETS.TASKS.STATUS.PENDING') }}
                </option>
                <option value="done">
                  {{ $t('CASE_TICKETS.TASKS.STATUS.DONE') }}
                </option>
                <option v-if="form.status === 'cancelled'" value="cancelled">
                  {{ $t('CASE_TICKETS.TASKS.STATUS.CANCELLED') }}
                </option>
              </select>
            </label>
          </div>

          <!-- Sin responsable: se pregunta antes de guardar (nadie la vería en su Mi día). -->
          <div
            v-if="askUnassigned"
            class="flex flex-wrap items-center gap-2 px-3 py-2 mt-1 text-sm border rounded-md bg-amber-50 border-amber-200 text-amber-800 dark:bg-amber-900/20 dark:border-amber-700 dark:text-amber-200"
          >
            <span class="flex-1 min-w-[12rem]">
              {{ $t('CASE_TICKETS.TASKS.UNASSIGNED_CONFIRM.TEXT') }}
            </span>
            <woot-button
              size="small"
              variant="clear"
              type="button"
              @click="chooseAssignee"
            >
              {{ $t('CASE_TICKETS.TASKS.UNASSIGNED_CONFIRM.CHOOSE') }}
            </woot-button>
            <woot-button
              size="small"
              color-scheme="warning"
              type="button"
              @click="saveUnassigned"
            >
              {{ $t('CASE_TICKETS.TASKS.UNASSIGNED_CONFIRM.SAVE') }}
            </woot-button>
          </div>
          <div class="flex items-center justify-end gap-2 mt-1">
            <woot-button
              variant="clear"
              type="button"
              @click="showModal = false"
            >
              {{
                viewing
                  ? $t('CASE_TICKETS.TASKS.MODAL.CLOSE')
                  : $t('CASE_TICKETS.TASKS.MODAL.CANCEL')
              }}
            </woot-button>
            <woot-button
              v-if="!viewing"
              :is-loading="isSaving"
              :disabled="!form.title.trim()"
              type="submit"
            >
              {{ $t('CASE_TICKETS.TASKS.MODAL.SAVE') }}
            </woot-button>
          </div>
        </form>
      </div>
    </woot-modal>

    <!-- Confirmación de borrado -->
    <woot-delete-modal
      :show="showDeleteConfirm"
      :on-close="closeDeleteConfirm"
      :on-confirm="confirmRemove"
      :title="$t('CASE_TICKETS.TASKS.DELETE_CONFIRM.TITLE')"
      :message="$t('CASE_TICKETS.TASKS.DELETE_CONFIRM.MESSAGE')"
      :message-value="pendingDelete ? `“${pendingDelete.title}”` : ''"
      :confirm-text="$t('CASE_TICKETS.TASKS.DELETE_CONFIRM.CONFIRM')"
      :reject-text="$t('CASE_TICKETS.TASKS.DELETE_CONFIRM.CANCEL')"
    />

    <!-- Menú de acciones de la fila (⋮ a la derecha). Arriba lo que se HACE con la
         tarea; abajo de la línea, lo que se consulta. Posición FIJA calculada con su
         tamaño real (rowMenuMixin): abre hacia arriba si no cabe. -->
    <div
      v-if="rowMenu"
      v-on-clickaway="closeRowMenu"
      class="js-row-menu fixed z-[9999] w-56 p-1 bg-white border rounded-md shadow-xl dark:bg-slate-800 border-slate-50 dark:border-slate-700"
      :style="rowMenuStyle()"
    >
      <WootDropdownMenu>
        <!-- Avance: lo hecho sin completarla (es un reporte, no una nota). Primera opción. -->
        <WootDropdownItem v-if="canReportProgress(rowMenu.row)">
          <woot-button
            variant="clear"
            color-scheme="secondary"
            size="small"
            icon="clipboard"
            @click="menuReportProgress"
          >
            {{ $t('TASK_REPORT.PROGRESS') }}
          </woot-button>
        </WootDropdownItem>
        <WootDropdownItem>
          <woot-button
            variant="clear"
            color-scheme="secondary"
            size="small"
            :icon="rowMenu.row.status === 'pending' ? 'edit' : 'eye-show'"
            @click="menuEdit"
          >
            {{
              rowMenu.row.status === 'pending'
                ? $t('CASE_TICKETS.TASKS.MENU.EDIT')
                : $t('CASE_TICKETS.TASKS.MENU.VIEW')
            }}
          </woot-button>
        </WootDropdownItem>
        <WootDropdownItem>
          <woot-button
            variant="clear"
            color-scheme="secondary"
            size="small"
            icon="comment-add"
            @click="menuAddNote"
          >
            {{ $t('CASE_TICKETS.TASKS.ADD_NOTE') }}
          </woot-button>
        </WootDropdownItem>
        <!-- Concluida o cancelada: regresa a pendiente para poder cambiarla. -->
        <WootDropdownItem
          v-if="['done', 'cancelled'].includes(rowMenu.row.status)"
        >
          <woot-button
            variant="clear"
            color-scheme="secondary"
            size="small"
            icon="arrow-clockwise"
            @click="menuReopen"
          >
            {{ $t('CANCEL_ITEM.REOPEN') }}
          </woot-button>
        </WootDropdownItem>
        <!-- Pasar a la agenda: la tarea se convierte en UNA tarea agendada. -->
        <WootDropdownItem
          v-if="
            rowMenu.row.status === 'pending' &&
            rowMenu.row.replaceable !== false &&
            !rowMenu.row.meetings_count
          "
        >
          <woot-button
            variant="clear"
            color-scheme="secondary"
            size="small"
            icon="calendar-clock"
            @click="menuSchedule"
          >
            {{ $t('CONVERT_ITEM.SCHEDULE') }}
          </woot-button>
        </WootDropdownItem>
        <WootDropdownItem v-if="rowMenu.row.status === 'pending'">
          <woot-button
            variant="clear"
            color-scheme="secondary"
            size="small"
            icon="dismiss-circle"
            @click="menuCancelTask"
          >
            {{ $t('CANCEL_ITEM.MENU') }}
          </woot-button>
        </WootDropdownItem>
        <!-- Borrar es solo para errores de captura: quien la creó en 24 h o un admin. -->
        <WootDropdownItem v-if="rowMenu.row.deletable !== false">
          <woot-button
            variant="clear"
            color-scheme="alert"
            size="small"
            icon="delete"
            @click="menuDelete"
          >
            {{ $t('CASE_TICKETS.TASKS.DELETE') }}
          </woot-button>
        </WootDropdownItem>
        <WootDropdownDivider />
        <!-- Todo lo de la tarea (notas, reportes, agendadas y cambios) en un solo lugar. -->
        <WootDropdownItem>
          <woot-button
            variant="clear"
            color-scheme="secondary"
            size="small"
            icon="document-list-clock"
            @click="menuHistory"
          >
            {{ $t('TASK_HISTORY.MENU') }}
          </woot-button>
        </WootDropdownItem>
      </WootDropdownMenu>
    </div>
    <CancelItemModal
      :show="!!cancelTarget"
      :item="cancelTarget"
      kind="task"
      :busy="cancelBusy"
      :error="cancelError"
      @close="cancelTarget = null"
      @submit="submitCancel"
    />
    <ScheduleTaskModal
      :show="!!scheduleTarget"
      :task="scheduleTarget"
      :busy="scheduleBusy"
      :error="scheduleError"
      @close="scheduleTarget = null"
      @submit="submitSchedule"
    />
    <!-- Al final: con el mismo z-index gana el último del DOM; así el reporte de
         cierre queda encima de cualquier otro modal (como en TicketTasks.vue). -->
    <TaskReportModal
      :item="reportItem"
      @close="closeReport"
      @reported="onReported"
    />
  </div>
</template>

<style lang="scss" scoped>
// Mismos ajustes de densidad que la tabla de tareas dentro del ticket.
.tasks-inbox-table-wrap {
  overflow: hidden;
}

.tasks-inbox-table-wrap::v-deep {
  .ve-table {
    height: 100%;
  }
  .ve-table-header-th {
    padding: var(--space-small) var(--space-one) !important;
    font-size: var(--font-size-mini) !important;
  }
  // Centrado vertical: las filas tienen alturas distintas (la tarea puede traer
  // descripción, el ticket folio + tipo + título). Con `top` los textos de una
  // sola línea quedaban pegados arriba y la fila se leía desalineada.
  .ve-table-body-td {
    padding: var(--space-small) var(--space-one) !important;
    vertical-align: middle;
    cursor: pointer;
  }
  .button-wrapper {
    @apply flex flex-row gap-1;
  }
}

// Editor enriquecido dentro del modal: caja con borde, barra de formato pegada
// arriba con separador (SIN margen negativo, que era lo que la hacía sobresalir
// por encima del borde) y contenido con su propio padding. Mismos valores que
// el modal de tareas dentro del ticket: es el mismo formulario en otro sitio.
.editor-wrap {
  @apply overflow-hidden bg-white border rounded-md border-slate-200 dark:border-slate-600 dark:bg-slate-900;
}

.message-editor::v-deep {
  .ProseMirror-menubar {
    @apply px-2 py-1 m-0 border-b border-slate-100 dark:border-slate-700 bg-slate-50 dark:bg-slate-800/60;
    min-height: unset;
    border-top-left-radius: 0.375rem;
    border-top-right-radius: 0.375rem;
  }

  // Alto FIJO: el editor no crece con el texto, scrollea por dentro. Así el
  // modal completo nunca necesita scroll.
  .ProseMirror-woot-style {
    @apply px-3 py-2 overflow-y-auto;
    height: 5.5rem;
  }
}

// Formulario compacto de la tarea (igual que dentro del caso).
.task-form {
  .field-label {
    @apply block mb-1 text-xs font-medium text-slate-600 dark:text-slate-300;
  }

  input[type='text'],
  input[type='date'] {
    @apply h-9 py-1 px-2 mb-0 text-sm;
  }

  // La flecha del select es su fondo: se deja espacio a la derecha para verla.
  select {
    @apply h-9 py-1 pl-2 pr-8 mb-0 text-sm;
  }
}

.prose-note::v-deep {
  ul {
    @apply list-disc ml-4;
  }
  ol {
    @apply list-decimal ml-4;
  }
  p {
    @apply m-0;
  }
  a {
    @apply underline text-woot-500;
  }
  code {
    @apply px-1 rounded bg-slate-100 dark:bg-slate-700;
  }
}
</style>
