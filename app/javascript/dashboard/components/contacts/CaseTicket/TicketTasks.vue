<!--
  @tickets_cases — Tareas / subtareas del ticket (osTicket "Tasks").
  Tabla con paginación + modal de alta/edición. El completado deja firma
  (fecha/hora + quién), que el backend deriva del cambio de estado.
  Autónomo (usa caseTasks API).
-->
<script>
import { localDateISO } from 'dashboard/helper/localDate';
import { mapGetters } from 'vuex';
import { dueDateInput, dueToIso, formatDueDay } from 'dashboard/helper/taskDue'; // vence: solo fecha
import { useAlert } from 'dashboard/composables';
import { VeTable } from 'vue-easytable';
import CaseTasksAPI from 'dashboard/api/caseTasks';
import CaseMeetingsAPI from 'dashboard/api/caseMeetings';
import TableFooter from 'dashboard/components/widgets/TableFooter.vue';
import WootMessageEditor from 'dashboard/components/widgets/WootWriter/Editor.vue';
import WootDropdownMenu from 'shared/components/ui/dropdown/DropdownMenu.vue';
import WootDropdownItem from 'shared/components/ui/dropdown/DropdownItem.vue';
import MessageFormatter from 'shared/helpers/MessageFormatter';
import caseAiWriter from 'dashboard/mixins/caseAiWriter';
import TaskReportModal from 'dashboard/views/gestorTickets/tasks/TaskReportModal.vue';
import taskReportFlow from 'dashboard/mixins/taskReportFlow';
import rowMenuMixin from 'dashboard/helper/rowMenu'; // menú de la fila (⋮ a la derecha)
import WootDropdownDivider from 'shared/components/ui/dropdown/DropdownDivider.vue';
import ScheduleTaskModal from 'dashboard/components/convert/ScheduleTaskModal.vue'; // pasarla a la agenda
import TaskHistoryModal from 'dashboard/views/gestorTickets/tasks/TaskHistoryModal.vue';
import ClientTaskEntries from 'dashboard/components/clientPortal/ClientTaskEntries.vue'; // tareas con el cliente
import CancelItemModal from 'dashboard/components/cancel/CancelItemModal.vue'; // cancelar con motivo
import TaskRecurrencesAPI from 'dashboard/api/taskRecurrences'; // tareas que se repiten
import RecurrenceFields from 'dashboard/components/recurrence/RecurrenceFields.vue';
import RecurrenceEditModal from 'dashboard/views/gestorTickets/recurring/RecurrenceEditModal.vue'; // editar la serie
import CaseRecurrenceHistory from './CaseRecurrenceHistory.vue'; // «Ver historial» de la serie
import {
  defaultRecurrence,
  caseRecurrencePayload,
  describeRecurrence,
  firstOutText,
  weekdayFollowsDate,
} from 'dashboard/components/recurrence/recurrence';
import {
  ESTIMATE_OPTIONS,
  formatMinutes,
  plannedAfterDue,
} from 'dashboard/helper/caseTaskPriority';

const PER_PAGE = 10;

// Prioridad PROPIA de la tarea (no la del ticket). Mismos colores que usa la
// bandeja de tareas para que un punto rojo signifique lo mismo en las dos.
const PRIORITY_DOT = {
  urgent: 'bg-red-500',
  high: 'bg-orange-500',
  medium: 'bg-blue-500',
  low: 'bg-slate-400',
};

// Para ordenar por importancia real, no alfabéticamente ("alta" < "baja").
const PRIORITY_RANK = { low: 0, medium: 1, high: 2, urgent: 3 };

export default {
  name: 'TicketTasks',
  components: {
    RecurrenceFields,
    RecurrenceEditModal,
    CaseRecurrenceHistory,
    VeTable,
    TableFooter,
    WootMessageEditor,
    WootDropdownMenu,
    WootDropdownItem,
    WootDropdownDivider,
    ScheduleTaskModal,
    TaskReportModal,
    TaskHistoryModal,
    ClientTaskEntries,
    CancelItemModal,
  },
  mixins: [caseAiWriter, taskReportFlow, rowMenuMixin],
  props: {
    ticketId: { type: [Number, String], required: true },
    // Ticket cerrado/cancelado = solo lectura: se ocultan las acciones para no
    // ofrecer botones que el backend va a rechazar con 422.
    isFrozen: { type: Boolean, default: false },
    // Plan-Clase-Proyecto P2 — en un proyecto una tarea puede ser «Hito».
    allowMilestones: { type: Boolean, default: false },
    // Plan Actividad del caso (P3) — en «Pendientes» del caso, sin orden elegido:
    // primero las pendientes, la más atrasada arriba; luego las concluidas.
    urgentFirst: { type: Boolean, default: false },
    // Pendientes del caso: 'single' = sin las que se repiten; 'recurring' = solo las que se repiten (con sus series
    // arriba y «Se repite» ya marcado al crear). Vacío = todas.
    only: { type: String, default: '' },
  },
  data() {
    return {
      // Las tareas que se repiten de este caso (activas o en pausa): la pestaña «Tareas que se repiten» y el 🔁.
      caseRecurrences: [],
      seeAllRecurrences: false, // ve toda la agenda: puede editar/pausar/eliminar las de otros
      editingSeries: null, // «Editar» de la serie
      seriesHistory: null, // «Ver historial» de la serie
      // «Se repite» (solo al crear): la tarea sale sola cada cierto tiempo, ligada a este caso.
      repeats: false,
      recurrence: defaultRecurrence(),
      audiences: ['internal', 'visible', 'client'], // tareas con el cliente
      // Cancelar con motivo: la tarea a cancelar, si está guardando y el error.
      cancelTarget: null,
      scheduleTarget: null,
      scheduleBusy: false,
      scheduleError: '',
      cancelBusy: false,
      cancelError: '',
      historyTaskId: null, // «Ver historial» de la tarea
      askUnassigned: false, // ¿guardar sin responsable?
      unassignedOk: false,
      tasks: [],
      // Plan-Plantilla-Tareas-Etapa — etapa actual y las siguientes con plantilla.
      stagePlan: { current: null, upcoming: [] },
      isLoading: false,
      isSaving: false,
      // Paginación en cliente: un ticket tiene decenas de tareas, no miles;
      // traerlas todas evita un contrato de `meta` en el endpoint.
      currentPage: 1,
      perPage: PER_PAGE,
      // Filtro de texto (título / descripción / responsable).
      filterText: '',
      // Orden por click en encabezado. Por defecto la más reciente primero.
      sortConfig: this.urgentFirst ? {} : { sequence: 'desc' },
      sortOption: {
        sortAlways: true,
        sortChange: params => this.onSortChange(params),
      },
      // Modal de alta/edición
      showModal: false,
      editingId: null,
      reportFromForm: false, // el reporte de cierre se pidió desde el formulario
      viewing: false, // modal en modo lectura (ticket cerrado)
      form: {
        title: '',
        description: '',
        assignee_id: '',
        due_at: '',
        status: 'pending',
        priority: 'medium',
        milestone: false,
        // Tareas con el cliente — quién la hace, si pide archivo y avisarle al crearla.
        audience: 'internal',
        requires_file: false,
        notify_client: true,
        required: false, // Plan-Plantilla-Tareas-Etapa — obligatoria para avanzar
        documentation: false,
        estimated_minutes: '', // Plan-Bandeja-Prioridad F1
        planned_on: '', // «Programada para» (fecha sin hora)
        // Solicitante: si ya existe se muestra fijo (requester_locked=true); en
        // tareas antiguas sin solicitante se puede elegir de la lista y se guarda.
        requester_name: '',
        requester_id: '',
        requester_locked: true,
      },
      // Menú de acciones por fila (posición fija fuera de la tabla para no quedar
      // recortado por el scroll de VeTable). { row, top, left, up }.
      rowMenu: null,
      // Tarea que se está completando desde la fila (para el spinner del botón).
      completingId: null,
      // @tickets_cases F5 (§11.2) — al completar una tarea con reuniones futuras
      // se muestran ANTES de tocar nada, con la casilla marcada por defecto (el
      // trabajo de esa tarea terminó) y el aviso de que cancelar no se deshace.
      orphanFor: null,
      orphanMeetings: [],
      cancelOrphans: true,
      isCompletingWithMeetings: false,
      // Modal de confirmación de borrado
      showDeleteConfirm: false,
      pendingDelete: null,
    };
  },
  computed: {
    ...mapGetters({
      agents: 'agents/getAgents',
      currentUser: 'getCurrentUser',
    }),
    // Nombre del agente actual: solicitante por defecto al crear una tarea.
    currentUserName() {
      return this.currentUser ? this.currentUser.name : '';
    },
    // Campo de `form` sobre el que actúa la IA (mixin caseAiWriter).
    aiFieldName() {
      return 'description';
    },
    doneCount() {
      return this.tasks.filter(t => t.status === 'done').length;
    },
    // Etiquetas de prioridad: las mismas que usa el ticket, para no traducir dos veces.
    priorityOptions() {
      return this.$t('CASE_TICKETS.PRIORITIES');
    },
    estimateOptions() {
      return ESTIMATE_OPTIONS;
    },
    // «Programada para» después del vencimiento: se avisa, no se bloquea.
    plannedLate() {
      return plannedAfterDue(this.form.planned_on, dueToIso(this.form.due_at));
    },
    // Filtro de texto: título, descripción y responsable.
    filteredTasks() {
      const q = this.filterText.trim().toLowerCase();
      if (!q) return this.tasks;
      return this.tasks.filter(
        t =>
          (t.title || '').toLowerCase().includes(q) ||
          this.plainPreview(t.description).toLowerCase().includes(q) ||
          (this.assigneeName(t) || '').toLowerCase().includes(q) ||
          (this.requesterName(t) || '').toLowerCase().includes(q)
      );
    },
    // Orden por la columna activa (una sola a la vez).
    sortedTasks() {
      if (this.only === 'recurring') return this.recurringRows;
      const [field, dir] = Object.entries(this.sortConfig)[0] || [];
      const rows = [...this.filteredTasks];
      if ((!field || !dir) && this.urgentFirst) {
        return rows.sort((a, b) => this.compareUrgent(a, b));
      }
      if (!field || !dir) return rows;
      const factor = dir === 'asc' ? 1 : -1;
      return rows.sort((a, b) => this.compareBy(a, b, field) * factor);
    },
    // «Tareas que se repiten»: un renglón por serie, con su tarea pendiente si hoy tiene (para «Terminar» y su menú);
    // si no, un renglón de la serie sola (placeholder) que dice cuándo sale.
    recurringRows() {
      return this.caseRecurrences.map(rec => {
        const pending = this.tasks
          .filter(
            t => t.task_recurrence_id === rec.id && t.status === 'pending'
          )
          .sort((a, b) => String(a.due_at).localeCompare(String(b.due_at)))[0];
        if (pending) return { ...pending, rec };
        return {
          id: `rec-${rec.id}`,
          placeholder: true,
          sequence: null,
          task_recurrence_id: rec.id, // para el 🔁
          title: rec.title,
          description: rec.description,
          status: 'scheduled',
          assignee: rec.assignee,
          requester: rec.user,
          rec,
        };
      });
    },
    totalPages() {
      return Math.max(1, Math.ceil(this.sortedTasks.length / this.perPage));
    },
    paginatedTasks() {
      const start = (this.currentPage - 1) * this.perPage;
      return this.sortedTasks.slice(start, start + this.perPage);
    },
    isEditing() {
      return !!this.editingId;
    },
    // Subtítulo del modal según el modo (crear / editar / ver).
    modalDescription() {
      if (this.viewing) return this.$t('CASE_TICKETS.TASKS.MODAL.VIEW_DESC');
      if (this.isEditing) return this.$t('CASE_TICKETS.TASKS.MODAL.EDIT_DESC');
      return this.$t('CASE_TICKETS.TASKS.MODAL.NEW_DESC');
    },
    // Click en la fila abre editar (o ver, si el ticket está cerrado). Se ignora
    // si el click fue sobre el checkbox o un botón de acción de la fila.
    eventCustomOption() {
      return {
        bodyRowEvents: ({ row }) => ({
          click: event => {
            if (event.target.closest('button, input, a')) return;
            // «Tareas que se repiten»: el renglón es la serie; se abre para editarla.
            if (this.only === 'recurring') {
              if (this.canChangeSeries(row.rec)) this.editingSeries = row.rec;
              return;
            }
            // Caso cerrado, o tarea concluida/cancelada: solo lectura (se reabre primero).
            if (this.isFrozen || row.status !== 'pending') this.openView(row);
            else this.openEdit(row);
          },
        }),
      };
    },
    // Columnas de VeTable. Las celdas se pintan con renderBodyCell (JSX), que es
    // como lo hace Chatwoot en ContactsTable.
    columns() {
      const cols = [
        {
          // Consecutivo estable por ticket (T001, T002…), estilo osTicket. A su
          // izquierda, el botón "…" con el menú de acciones (misma columna).
          field: 'sequence',
          key: 'sequence',
          title: this.$t('CASE_TICKETS.TASKS.TABLE.NUM'),
          align: 'left',
          width: 72,
          sortBy: this.sortConfig.sequence || '',
          // Color del folio según estado: verde concluida, rojo atrasada, azul
          // en tiempo. Tonos claros (shade 300/400) para que no pesen.
          renderBodyCell: ({ row }) => (
            <div class="flex items-center gap-2">
              <button
                type="button"
                title={this.$t('TASK_HISTORY.MENU')}
                class={`p-0 font-mono text-sm font-semibold whitespace-nowrap hover:underline ${this.seqClass(
                  row
                )}`}
                onClick={e => {
                  e.stopPropagation();
                  if (row.placeholder) this.seriesHistory = row.rec;
                  else this.historyTaskId = row.id;
                }}
              >
                {row.placeholder ? '—' : this.seqLabel(row.sequence)}
              </button>
            </div>
          ),
        },
        {
          field: 'title',
          key: 'title',
          title: this.$t('CASE_TICKETS.TASKS.TABLE.TASK'),
          align: 'left',
          width: 340,
          sortBy: this.sortConfig.title || '',
          // Título + descripción recortados a una línea al ancho de la columna
          // (como las notas). El contenido completo con formato va en el modal.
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
                {this.clientChip(row)}
                {row.task_recurrence_id ? (
                  <span
                    class="mr-1 text-woot-500"
                    title={this.recurrenceTitle(row)}
                  >
                    🔁
                  </span>
                ) : null}
                {row.milestone ? (
                  <span class="mr-1.5 px-1.5 py-0.5 text-[10px] font-semibold rounded-full bg-indigo-100 text-indigo-800 dark:bg-indigo-900/40 dark:text-indigo-300 no-underline inline-block">
                    {this.$t('CASE_TICKETS.TASKS.MILESTONE')}
                  </span>
                ) : null}
                {row.required ? (
                  <span
                    class="mr-2 px-1.5 py-0.5 text-[10px] font-semibold rounded-full bg-amber-100 text-amber-800 dark:bg-amber-900/40 dark:text-amber-200 no-underline inline-block"
                    title={
                      row.stage
                        ? this.$t('CASE_TICKETS.TASKS.STAGE.REQUIRED_HINT', {
                            stage: row.stage,
                          })
                        : ''
                    }
                  >
                    {this.$t('CASE_TICKETS.TASKS.STAGE.REQUIRED')}
                  </span>
                ) : null}
                {row.team && !row.assignee ? (
                  <span class="mr-2 px-1.5 py-0.5 text-[10px] rounded-full bg-slate-100 text-slate-600 dark:bg-slate-700 dark:text-slate-300 no-underline inline-block">
                    {this.$t('CASE_TICKETS.TASKS.STAGE.TEAM', {
                      team: row.team.name,
                    })}
                  </span>
                ) : null}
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
          // Prioridad de la TAREA, independiente de la del ticket.
          field: 'priority',
          key: 'priority',
          title: this.$t('CASE_TICKETS.TASKS.TABLE.PRIORITY'),
          align: 'left',
          width: 120,
          sortBy: this.sortConfig.priority || '',
          renderBodyCell: ({ row }) => (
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
          width: 150,
          sortBy: this.sortConfig.requester || '',
          renderBodyCell: ({ row }) => this.requesterName(row) || '—',
        },
        {
          field: 'assignee',
          key: 'assignee',
          title: this.$t('CASE_TICKETS.TASKS.TABLE.ASSIGNEE'),
          align: 'left',
          width: 150,
          sortBy: this.sortConfig.assignee || '',
          renderBodyCell: ({ row }) => this.assigneeName(row) || '—',
        },
        {
          field: 'due_at',
          key: 'due_at',
          title: this.$t('CASE_TICKETS.TASKS.TABLE.DUE'),
          align: 'left',
          width: 160,
          sortBy: this.sortConfig.due_at || '',
          renderBodyCell: ({ row }) => (
            <div class="flex items-center gap-1">
              <span
                class={
                  this.isOverdue(row)
                    ? 'text-xs font-bold text-red-600 dark:text-red-400'
                    : 'text-xs text-slate-600 dark:text-slate-300'
                }
              >
                {formatDueDay(row.due_at) || '—'}
              </span>
              {/* @tickets_cases F6 (§11.4) — la tarea tiene reuniones agendadas
                  DESPUÉS de su vencimiento. Es el marcador hermano del de tarea
                  vencida: señala, no corrige. */}
              {row.meetings_beyond_due ? (
                <fluent-icon
                  icon="warning"
                  size="14"
                  class="text-amber-500"
                  title={this.$t('CASE_TICKETS.TASKS.MEETINGS_BEYOND_DUE', {
                    count: row.meetings_beyond_due,
                  })}
                />
              ) : null}
            </div>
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
          width: 180,
          sortBy: this.sortConfig.status || '',
          renderBodyCell: ({ row }) => {
            // La serie sin tarea pendiente hoy: cuándo sale (o en pausa).
            if (row.placeholder) {
              return (
                <span class="text-xs whitespace-nowrap text-slate-500 dark:text-slate-400">
                  {this.seriesStateLabel(row.rec)}
                </span>
              );
            }
            // Cancelada (ya no se va a hacer): sin «Completar»; se reabre desde el menú.
            if (row.status === 'cancelled') {
              return (
                <span
                  class="text-sm text-slate-500 dark:text-slate-400"
                  title={row.cancel_reason || ''}
                >
                  {this.statusLabel(row.status)}
                </span>
              );
            }
            if (row.status !== 'done') {
              // Ticket cerrado: no hay acción posible, pero el estado se sigue
              // leyendo (antes esta celda quedaba en blanco).
              if (this.isFrozen) {
                return (
                  <span class="text-sm text-slate-600 dark:text-slate-300">
                    {this.statusLabel(row.status)}
                  </span>
                );
              }
              // Plan-Plantilla-Tareas-Etapa T3 — «Documenta…» no se palomea a mano.
              if (row.documentation) {
                return (
                  <span
                    class="text-xs text-amber-700 dark:text-amber-300"
                    title={this.$t('CASE_TICKETS.TASKS.STAGE.DOC_HINT')}
                  >
                    {this.$t('CASE_TICKETS.TASKS.STAGE.DOC_AUTO')}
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
                  {this.only === 'recurring'
                    ? this.$t('CASE_TICKETS.TASKS.RECURRING.FINISH')
                    : this.$t('CASE_TICKETS.TASKS.COMPLETE')}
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
        // Acciones: los tres puntos al final, en una columna FIJA a la derecha
        // (la tabla es más ancha que la pantalla y se mueve de lado).
        {
          field: 'id',
          key: 'actions',
          title: '',
          width: 48,
          fixed: 'right',
          align: 'center',
          renderBodyCell: ({ row }) =>
            this.isFrozen ? null : (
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
      return this.only === 'recurring' ? this.recurringColumns(cols) : cols;
    },
    // Ancho total de las columnas: con él la tabla se mueve de lado dentro de su
    // caja y la columna de acciones queda fija a la derecha.
    tableWidth() {
      return this.columns.reduce((sum, c) => sum + (c.width || 0), 0);
    },
  },
  watch: {
    // Si elige a alguien con el aviso abierto, el aviso sobra.
    'form.assignee_id'(value) {
      if (value) this.askUnassigned = false;
    },
    // Se repite cada semana: el día sigue a «Programada para» (antes quedaba el de hoy y la primera se brincaba días).
    'form.planned_on'(date) {
      if (!this.isEditing)
        this.recurrence = weekdayFollowsDate(this.recurrence, date);
    },
    ticketId() {
      this.currentPage = 1;
      this.load();
    },
    // @tickets_cases P4 — reporta el total al padre (badge del tab "Tareas").
    tasks() {
      // En «Tareas que se repiten» cuenta las series y las que hoy tienen tarea pendiente.
      const recurring = this.only === 'recurring';
      this.$emit(
        'count',
        recurring ? this.recurringRows.length : this.tasks.length
      );
      // Las que faltan: la pestaña dice «pendientes/total».
      this.$emit(
        'pending',
        recurring
          ? this.recurringRows.filter(r => !r.placeholder).length
          : this.tasks.filter(t => t.status === 'pending').length
      );
      // Si borrar dejó la última página vacía, retroceder para no ver un hueco.
      if (this.currentPage > this.totalPages)
        this.currentPage = this.totalPages;
    },
    // Al filtrar, vuelve a la primera página para no quedar en una vacía.
    filterText() {
      this.currentPage = 1;
    },
  },
  mounted() {
    this.$store.dispatch('agents/get');
    this.load();
  },
  methods: {
    // Recarga la tabla desde el servidor (botón "Actualizar").
    refresh() {
      this.load();
    },
    // ── Menú de acciones por fila: openRowMenu/closeRowMenu en rowMenuMixin ──
    menuAddNote() {
      const task = this.rowMenu && this.rowMenu.row;
      this.closeRowMenu();
      if (task) this.$emit('addNote', task);
    },
    menuDelete() {
      const task = this.rowMenu && this.rowMenu.row;
      this.closeRowMenu();
      if (task) this.remove(task);
    },
    // Cancelar (ya no se va a hacer) o reabrir una cancelada.
    // Desde Tareas agendadas («Ver la tarea»): la abre como la abriría el clic en su fila.
    openTaskById(id) {
      const task = this.tasks.find(t => t.id === id);
      if (!task) return;
      if (this.isFrozen || task.status !== 'pending') this.openView(task);
      else this.openEdit(task);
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
      if (task) await this.reopenTask(task);
    },
    // ¿Se puede pasar a la agenda? Pendiente, sin sesiones agendadas, y que no sea
    // obligatoria, de la etapa ni del cliente (esas solo se agendan por sesión).
    canMoveToAgenda(task) {
      return (
        task.status === 'pending' &&
        task.replaceable !== false &&
        !task.meetings_count
      );
    },
    // Pasar a la agenda: la tarea sale de Tareas y queda como UNA tarea agendada.
    menuMoveToAgenda() {
      const task = this.rowMenu && this.rowMenu.row;
      this.closeRowMenu();
      if (!task) return;
      this.scheduleError = '';
      this.scheduleTarget = task;
    },
    async submitMoveToAgenda(data) {
      this.scheduleBusy = true;
      this.scheduleError = '';
      try {
        const { data: res } = await CaseTasksAPI.schedule(
          this.ticketId,
          this.scheduleTarget.id,
          data
        );
        this.scheduleTarget = null;
        await this.load();
        this.$emit('saved');
        this.$emit('meetingsChanged');
        this.$emitter.emit('caseToastMessage', {
          message: this.$t(
            res.mode === 'linked'
              ? 'CONVERT_ITEM.LINKED'
              : 'CONVERT_ITEM.SCHEDULED',
            { title: res.meeting.title }
          ),
          icon: 'calendar',
        });
      } catch (e) {
        this.scheduleError = e.response?.data?.error || '';
      } finally {
        this.scheduleBusy = false;
      }
    },
    menuCancelTask() {
      const task = this.rowMenu && this.rowMenu.row;
      this.closeRowMenu();
      if (!task) return;
      if (task.status === 'cancelled') this.reopenTask(task);
      else this.openCancel(task);
    },
    openCancel(task) {
      this.cancelError = '';
      this.cancelTarget = task;
    },
    async submitCancel(reason) {
      this.cancelBusy = true;
      this.cancelError = '';
      try {
        const { data } = await CaseTasksAPI.cancelTask(
          this.ticketId,
          this.cancelTarget.id,
          reason
        );
        this.replace(data.case_task);
        this.cancelTarget = null;
        this.$emit('saved');
      } catch (e) {
        this.cancelError = e.response?.data?.error || '';
      } finally {
        this.cancelBusy = false;
      }
    },
    async reopenTask(task) {
      const { data } = await CaseTasksAPI.updateTask(this.ticketId, task.id, {
        status: 'pending',
      });
      this.replace(data.case_task);
      this.$emit('saved');
    },
    // @tickets_cases F2 — reuniones de la tarea (mismo patrón que las notas).
    menuAddMeeting() {
      const task = this.rowMenu && this.rowMenu.row;
      this.closeRowMenu();
      if (task) this.$emit('addMeeting', task);
    },
    // VeTable emite { field: 'asc'|'desc'|'' }. Solo una columna activa a la vez.
    onSortChange(params) {
      const field = Object.keys(params).find(k => params[k]);
      this.sortConfig = field ? { [field]: params[field] } : {};
      this.currentPage = 1;
    },
    // Pendientes primero (la que vence antes arriba; sin fecha al final), luego
    // las concluidas y canceladas; empate → la más nueva arriba.
    compareUrgent(a, b) {
      const rank = t => ({ pending: 0, done: 1 })[t.status] ?? 2;
      const due = t =>
        t.status === 'pending' && t.due_at
          ? new Date(t.due_at).getTime()
          : Infinity;
      return (
        rank(a) - rank(b) ||
        due(a) - due(b) ||
        (b.sequence || 0) - (a.sequence || 0)
      );
    },
    // Comparador por campo para el orden en cliente.
    compareBy(a, b, field) {
      if (field === 'sequence') return (a.sequence || 0) - (b.sequence || 0);
      if (field === 'notes_count')
        return (a.notes_count || 0) - (b.notes_count || 0);
      if (field === 'title')
        return (a.title || '').localeCompare(b.title || '');
      // Columna Estado: primero las pendientes, y entre las concluidas por
      // fecha de completado (la firma es lo que se ve en la celda).
      if (field === 'status') {
        const rank = t => (t.status === 'done' ? 1 : 0);
        return (
          rank(a) - rank(b) ||
          new Date(a.completed_at || 0) - new Date(b.completed_at || 0)
        );
      }
      // Por importancia, no por nombre: "Alta" iría antes que "Baja" alfabéticamente.
      if (field === 'priority')
        return (
          (PRIORITY_RANK[a.priority] ?? 1) - (PRIORITY_RANK[b.priority] ?? 1)
        );
      if (field === 'assignee')
        return (this.assigneeName(a) || '').localeCompare(
          this.assigneeName(b) || ''
        );
      if (field === 'requester')
        return (this.requesterName(a) || '').localeCompare(
          this.requesterName(b) || ''
        );
      if (field === 'due_at')
        return new Date(a.due_at || 0) - new Date(b.due_at || 0);
      return 0;
    },
    async load() {
      if (!this.ticketId) return;
      this.isLoading = true;
      try {
        const [{ data }, recs] = await Promise.all([
          CaseTasksAPI.getAll(this.ticketId),
          TaskRecurrencesAPI.list({ case_ticket_id: this.ticketId }).catch(
            () => null
          ),
        ]);
        if (recs) {
          this.caseRecurrences = recs.data.task_recurrences || [];
          this.seeAllRecurrences = !!recs.data.see_all;
        }
        // Las de una serie viva van en «Tareas que se repiten»; las de una que ya se eliminó regresan a «Tareas».
        const live = new Set(this.caseRecurrences.map(r => r.id));
        const all = data.case_tasks || [];
        if (this.only === 'single')
          this.tasks = all.filter(t => !live.has(t.task_recurrence_id));
        else if (this.only === 'recurring')
          this.tasks = all.filter(t => live.has(t.task_recurrence_id));
        else this.tasks = all;
        this.stagePlan = data.stage_plan || { current: null, upcoming: [] };
      } finally {
        this.isLoading = false;
      }
    },
    // Completa la tarea desde la fila, sin abrir el modal. El backend deriva la
    // firma (fecha + quién) del cambio de estado, así que basta con el status.
    complete(task) {
      if (this.completingId) return;
      // Las del cliente no llevan reporte (lo hace el cliente en su portal).
      if (task.report_required === false) {
        this.continueComplete(task);
        return;
      }
      this.askReport({ type: 'task', id: task.id, title: task.title }, () =>
        this.continueComplete(task)
      );
    },
    async continueComplete(task) {
      // F5 — ¿esta tarea deja reuniones futuras huérfanas? Si sí, se pregunta.
      const orphans = await this.fetchOrphans(task);
      if (orphans.length) {
        this.orphanFor = task;
        this.orphanMeetings = orphans;
        this.cancelOrphans = true;
        return;
      }
      await this.completeTask(task);
    },
    async fetchOrphans(task) {
      try {
        const { data } = await CaseMeetingsAPI.upcoming(this.ticketId, {
          case_task_id: task.id,
        });
        return data.case_meetings || [];
      } catch (e) {
        return [];
      }
    },
    closeOrphanDialog() {
      this.orphanFor = null;
      this.orphanMeetings = [];
    },
    async confirmComplete() {
      const task = this.orphanFor;
      const cancelMeetings = this.cancelOrphans;
      this.isCompletingWithMeetings = true;
      try {
        await this.completeTask(task, cancelMeetings);
        this.closeOrphanDialog();
      } finally {
        this.isCompletingWithMeetings = false;
      }
    },
    async completeTask(task, cancelMeetings = false) {
      this.completingId = task.id;
      try {
        const { data } = await CaseTasksAPI.updateTask(
          this.ticketId,
          task.id,
          { status: 'done' },
          { cancel_meetings: cancelMeetings }
        );
        this.replace(data.case_task);
        this.$emitter.emit('caseToastMessage', {
          message: data.cancelled_meetings
            ? this.$t('CASE_TICKETS.TASKS.TOAST_COMPLETED_MEETINGS', {
                task: task.title,
                count: data.cancelled_meetings,
              })
            : this.$t('CASE_TICKETS.TASKS.TOAST_COMPLETED', {
                task: task.title,
              }),
          icon: 'checkmark',
        });
        // El reporte entra a Notas y Avance; las canceladas, a la pestaña Reuniones.
        this.$emit('changed');
        this.$emit('saved'); // P2 — un hito hecho mueve el avance del proyecto
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.TASKS.COMPLETE_ERROR'),
        });
      } finally {
        this.completingId = null;
      }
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
    // Los botones del historial hacen lo mismo que el menú de la fila.
    onHistoryAction({ kind, task }) {
      const row = this.tasks.find(t => t.id === task.id) || task;
      if (kind === 'progress') this.reportProgress(row);
      if (kind === 'note') this.$emit('addNote', row);
      if (kind === 'schedule') this.$emit('addMeeting', row);
      if (kind === 'complete') this.complete(row);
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
        case_ticket_id: Number(this.ticketId),
      });
    },
    priorityDot(priority) {
      return PRIORITY_DOT[priority] || PRIORITY_DOT.medium;
    },
    priorityLabel(key) {
      return this.priorityOptions[key] || key;
    },
    minutesLabel(value) {
      return formatMinutes(value);
    },
    // Tareas con el cliente — la etiqueta de la fila: del cliente (en proceso / hecha por)
    // o visible al cliente.
    clientChip(row) {
      if (row.status === 'cancelled' && row.cancel_reason) {
        return (
          <span class="mr-1.5 px-1.5 py-0.5 text-[10px] rounded-full bg-slate-100 text-slate-600 dark:bg-slate-700 dark:text-slate-300 no-underline inline-block">
            {this.$t('CANCEL_ITEM.DONE', { reason: row.cancel_reason })}
          </span>
        );
      }
      if (row.audience === 'client') {
        let text = this.$t('CLIENT_TASKS.CHIP_CLIENT');
        if (row.status === 'pending' && row.client_status === 'in_progress') {
          text += ` · ${this.$t('CLIENT_TASKS.IN_PROGRESS')}`;
        }
        if (row.status === 'done' && row.completed_by_contact) {
          text += ` · ${this.$t('CLIENT_TASKS.DONE_BY', {
            name: row.completed_by_contact,
          })}`;
        }
        if (row.client_entries_count)
          text += ` · 💬 ${row.client_entries_count}`;
        return (
          <span class="mr-1.5 px-1.5 py-0.5 text-[10px] font-semibold rounded-full bg-violet-100 text-violet-800 dark:bg-violet-900/40 dark:text-violet-200 no-underline inline-block">
            {text}
          </span>
        );
      }
      if (row.audience === 'visible') {
        return (
          <span class="mr-1.5 px-1.5 py-0.5 text-[10px] rounded-full bg-sky-50 text-sky-700 dark:bg-sky-900/30 dark:text-sky-300 no-underline inline-block">
            {this.$t('CLIENT_TASKS.CHIP_VISIBLE')}
          </span>
        );
      }
      return null;
    },
    // Tareas con el cliente — si no se le pudo avisar, decir por qué.
    alertClientNotice(notice) {
      if (!notice) return;
      useAlert(
        this.$t(
          notice.sent
            ? 'CLIENT_TASKS.NOTICE.SENT'
            : `CLIENT_TASKS.NOTICE.${notice.reason}`
        )
      );
    },
    // Tareas con el cliente — la regresamos a pendiente desde el panel del portal.
    async onClientReturned() {
      this.form.status = 'pending';
      await this.load();
      this.$emit('saved');
    },
    openCreate() {
      this.editingId = null;
      this.viewing = false;
      this.askUnassigned = false;
      this.unassignedOk = false;
      this.form = {
        title: '',
        description: '',
        assignee_id: '',
        due_at: '',
        status: 'pending',
        priority: 'medium',
        milestone: false,
        // Tareas con el cliente — quién la hace, si pide archivo y avisarle al crearla.
        audience: 'internal',
        requires_file: false,
        notify_client: true,
        required: false, // Plan-Plantilla-Tareas-Etapa — obligatoria para avanzar
        documentation: false,
        estimated_minutes: '', // Plan-Bandeja-Prioridad F1
        planned_on: '', // «Programada para» (fecha sin hora)
        // Solicitante = agente actual al crear (fijo; el backend lo confirma).
        requester_name: this.currentUserName,
        requester_id: '',
        requester_locked: true,
      };
      this.repeats = this.only === 'recurring';
      this.recurrence = defaultRecurrence();
      this.resetAi();
      this.showModal = true;
      this.$nextTick(() => this.$refs.titleInput?.focus());
    },
    // Mensaje sin tareas: en «Tareas que se repiten» dice si hay series o cómo crear una.
    emptyText() {
      return this.only === 'recurring'
        ? this.$t('CASE_TICKETS.TASKS.RECURRING.EMPTY')
        : this.$t('CASE_TICKETS.TASKS.EMPTY');
    },
    // «Tareas que se repiten»: sin Prioridad ni Vence; en su lugar «Se repite» (cada cuánto y la próxima).
    recurringColumns(cols) {
      const repeats = {
        field: 'rec',
        key: 'repeats',
        title: this.$t('CASE_TICKETS.TASKS.RECURRING.COLUMN'),
        align: 'left',
        width: 260,
        renderBodyCell: ({ row }) => (
          <div class="overflow-hidden">
            <p class="m-0 text-sm truncate text-slate-700 dark:text-slate-200">
              {describeRecurrence(row.rec, this)}
            </p>
            <p
              class="m-0 text-xs truncate text-slate-500 dark:text-slate-400"
              title={this.nextLabel(row.rec)}
            >
              {this.nextLabel(row.rec)}
            </p>
          </div>
        ),
      };
      const out = cols.filter(c => !['priority', 'due_at'].includes(c.key));
      out.splice(out.findIndex(c => c.key === 'title') + 1, 0, repeats);
      return out;
    },
    // «Próxima: 07 dic»; en «después de hacerla» con una pendiente aún no hay fecha: se dice de qué depende.
    nextLabel(rec) {
      const t = this.$t.bind(this);
      if (rec.status === 'paused')
        return t('CASE_TICKETS.TASKS.RECURRING.PAUSED');
      if (rec.next_on)
        return t('CASE_TICKETS.TASKS.RECURRING.NEXT', {
          date: formatDueDay(rec.next_on),
        });
      if (rec.mode === 'after_done') {
        const every = Number(rec.every) || 1;
        const unit = this.$tc(
          `RECURRING_TASKS.UNIT_${rec.unit.toUpperCase()}`,
          every
        );
        return t('CASE_TICKETS.TASKS.RECURRING.NEXT_AFTER_DONE', {
          span: `${every} ${unit}`,
        });
      }
      return t('CASE_TICKETS.TASKS.RECURRING.NO_NEXT');
    },
    // Estado de la serie sin tarea pendiente hoy.
    seriesStateLabel(rec) {
      if (rec.status === 'paused')
        return this.$t('CASE_TICKETS.TASKS.RECURRING.PAUSED');
      return rec.next_on
        ? this.$t('CASE_TICKETS.TASKS.RECURRING.OUT_ON', {
            date: formatDueDay(rec.next_on),
          })
        : '—';
    },
    seriesToggleIcon(rec) {
      return rec.status === 'paused' ? 'play-circle' : 'clock';
    },
    // Quien la programó, su responsable o quien ve toda la agenda.
    canChangeSeries(rec) {
      return !!rec && !this.isFrozen && (rec.mine || this.seeAllRecurrences);
    },
    menuSeries(kind) {
      const rec = this.rowMenu && this.rowMenu.row && this.rowMenu.row.rec;
      this.closeRowMenu();
      if (!rec) return;
      if (kind === 'edit') this.editingSeries = rec;
      if (kind === 'history') this.seriesHistory = rec;
      if (kind === 'toggle')
        this.changeSeries(() =>
          TaskRecurrencesAPI.updateRecurrence(rec.id, {
            status: rec.status === 'paused' ? 'active' : 'paused',
          })
        );
      if (kind === 'end') {
        // eslint-disable-next-line no-alert
        const ok = window.confirm(
          this.$t('CASE_TICKETS.TASKS.RECURRING.END_CONFIRM', {
            title: rec.title,
          })
        );
        if (ok) this.changeSeries(() => TaskRecurrencesAPI.end(rec.id));
      }
    },
    async changeSeries(call) {
      try {
        await call();
        await this.load();
        this.$emit('recurringSaved'); // al eliminarla, su pendiente regresa a «Tareas»
      } catch {
        useAlert(this.$t('CASE_TICKETS.TASKS.RECURRING.ERROR'));
      }
    },
    onSeriesSaved() {
      this.editingSeries = null;
      this.load();
    },
    openSeriesTask(task) {
      this.seriesHistory = null;
      this.historyTaskId = task.id;
    },
    // 🔁: «Se repite cada …» de la serie de la que salió la tarea.
    recurrenceTitle(row) {
      const rec = this.caseRecurrences.find(
        r => r.id === row.task_recurrence_id
      );
      return rec
        ? this.$t('CASE_TICKETS.TASKS.RECURRING.FROM', {
            when: describeRecurrence(rec, this),
          })
        : this.$t('CASE_TICKETS.TASKS.RECURRING.FROM_ENDED');
    },
    // Tarea que se repite en este caso: se programa (TaskRecurrence) y la primera sale hoy si toca.
    async createRecurring(title) {
      const start = this.form.planned_on || localDateISO();
      if (
        this.recurrence.mode === 'fixed' &&
        this.recurrence.unit === 'week' &&
        !this.recurrence.weekdays.length
      ) {
        useAlert(this.$t('RECURRING_TASKS.WEEKDAYS_REQUIRED'));
        return;
      }
      this.isSaving = true;
      try {
        const { data } = await TaskRecurrencesAPI.create(
          caseRecurrencePayload(
            { ...this.form, title },
            this.recurrence,
            this.ticketId,
            start
          )
        );
        useAlert(
          this.$t('CASE_TICKETS.TASKS.MODAL.REPEATS_SAVED', {
            when: describeRecurrence(this.recurrence, this),
            first: firstOutText(data && data.task_recurrence, this),
          })
        );
        this.showModal = false;
        await this.load();
        this.$emit('recurringSaved');
        this.$emit('saved');
      } catch (e) {
        useAlert(
          e.response?.data?.error ||
            this.$t('CASE_TICKETS.TASKS.MODAL.REPEATS_ERROR')
        );
      } finally {
        this.isSaving = false;
      }
    },
    openEdit(task) {
      this.editingId = task.id;
      this.viewing = false;
      this.askUnassigned = false;
      this.unassignedOk = false;
      this.loadForm(task);
      this.resetAi();
      this.showModal = true;
      this.$nextTick(() => this.$refs.titleInput?.focus());
    },
    // Ticket cerrado: abre la tarea en modo lectura (ver el detalle, no cambiarlo).
    openView(task) {
      this.editingId = task.id;
      this.viewing = true;
      this.loadForm(task);
      this.resetAi();
      this.showModal = true;
    },
    loadForm(task) {
      this.form = {
        title: task.title || '',
        description: task.description || '',
        assignee_id: task.assignee_id || '',
        due_at: dueDateInput(task.due_at),
        status: task.status || 'pending',
        cancel_reason: task.cancel_reason || '',
        priority: task.priority || 'medium',
        milestone: !!task.milestone,
        audience: task.audience || 'internal',
        requires_file: !!task.requires_file,
        client_status: task.client_status || null,
        required: !!task.required,
        documentation: !!task.documentation,
        estimated_minutes: task.estimated_minutes || '',
        planned_on: task.planned_on || '',
        // Con solicitante: se muestra fijo. Sin solicitante (tarea antigua): la
        // lista queda editable para asignarlo y guardarlo.
        requester_name: (task.requester && task.requester.name) || '',
        requester_id: task.requester_id || '',
        requester_locked: !!task.requester,
      };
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
      if (!title || this.isSaving) return false;
      if (this.repeats && !this.isEditing) {
        this.createRecurring(title);
        return false;
      }
      // Concluirla desde el formulario también pide el reporte.
      const editing = this.tasks.find(t => t.id === this.editingId);
      const concludes =
        editing &&
        editing.status !== 'done' &&
        editing.report_required !== false;
      // La confirmación de «sin responsable» vive dentro del formulario: va antes del reporte,
      // que se pide con el formulario ya cerrado.
      if (this.needsAssigneeConfirm(editing?.assignee_id, !!editing)) {
        this.askUnassigned = true;
        return false;
      }
      if (this.form.status === 'done' && concludes && !reported) {
        // 2026-12-07 — como en Tareas: se cierra el formulario para que el reporte quede a la
        // vista; lo escrito se queda para guardar al mandarlo. Si se cancela, vuelve a abrirse.
        this.showModal = false;
        this.reportFromForm = true;
        this.askReport({ type: 'task', id: editing.id, title }, () => {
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
        audience: this.form.audience || 'internal',
        requires_file:
          this.form.audience === 'client' && !!this.form.requires_file,
      };
      if (payload.audience === 'client') payload.assignee_id = '';
      if (this.allowMilestones) payload.milestone = !!this.form.milestone;
      if (this.stagePlan.current && !this.form.documentation)
        payload.required = !!this.form.required;
      // Solicitante editable (tarea sin solicitante previo): se manda para fijarlo.
      if (!this.form.requester_locked) {
        payload.requester_id = this.form.requester_id || '';
      }
      this.isSaving = true;
      try {
        if (this.isEditing) {
          const { data } = await CaseTasksAPI.updateTask(
            this.ticketId,
            this.editingId,
            payload
          );
          this.replace(data.case_task);
        } else {
          const { data } = await CaseTasksAPI.createTask(
            this.ticketId,
            payload,
            {
              notifyClient:
                payload.audience === 'client' && !!this.form.notify_client,
            }
          );
          this.alertClientNotice(data.client_notice);
          this.tasks = [...this.tasks, data.case_task];
          // Por defecto la más reciente va primero: saltamos a la página 1 para
          // ver la tarea recién creada arriba.
          this.currentPage = 1;
        }
        this.showModal = false;
        this.$emit('saved');
      } catch (error) {
        if (!reported) throw error;
        // El reporte ya se mandó pero no se pudo concluir: vuelve el formulario con lo escrito.
        this.showModal = true;
        useAlert(
          error?.response?.data?.error ||
            this.$t('CASE_TICKETS.TASKS.COMPLETE_ERROR')
        );
        return false;
      } finally {
        this.isSaving = false;
      }
      return true;
    },
    // Cerrar el reporte sin mandarlo: si venía del formulario, el formulario regresa.
    closeReport() {
      this.cancelReport();
      if (this.reportFromForm && this.editingId) this.showModal = true;
      this.reportFromForm = false;
    },
    // Etiqueta del estado (como la tabla de tickets muestra el estado del ticket).
    statusLabel(status) {
      if (status === 'cancelled') {
        return this.$t('CASE_TICKETS.TASKS.STATUS.CANCELLED');
      }
      return status === 'done'
        ? this.$t('CASE_TICKETS.TASKS.STATUS.DONE')
        : this.$t('CASE_TICKETS.TASKS.STATUS.PENDING');
    },
    // Preview en texto plano para la tabla: renderiza el markdown y le quita las
    // etiquetas, así la fila no muestra `**` ni HTML.
    plainPreview(text) {
      if (!text) return '';
      const tmp = document.createElement('div');
      tmp.innerHTML = this.formatMarkdown(text);
      return (tmp.textContent || '').replace(/\s+/g, ' ').trim();
    },
    // Pide confirmación antes de borrar (modal estándar de Chatwoot).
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
        await CaseTasksAPI.deleteTask(this.ticketId, task.id);
      } catch (e) {
        // Ya no se puede borrar (no la creó, o pasaron 24 h): se cancela con su motivo.
        this.pendingDelete = null;
        if (e.response?.data?.cancel_instead) {
          useAlert(this.$t('CANCEL_ITEM.DELETE_RESTRICTED'));
          if (task.status === 'pending') this.openCancel(task);
        }
        return;
      }
      this.tasks = this.tasks.filter(t => t.id !== task.id);
      this.pendingDelete = null;
      this.$emit('saved');
      // Aviso en rojo (mismo toast que asignar/completar, variante danger).
      this.$emitter.emit('caseToastMessage', {
        message: this.$t('CASE_TICKETS.TASKS.TOAST_DELETED', {
          task: task.title,
        }),
        icon: 'delete',
        variant: 'danger',
      });
    },
    replace(updated) {
      this.tasks = this.tasks.map(t => (t.id === updated.id ? updated : t));
    },
    changePage(page) {
      this.currentPage = Math.min(Math.max(1, page), this.totalPages);
    },
    assigneeName(task) {
      return task.assignee ? task.assignee.name : '';
    },
    requesterName(task) {
      return task.requester ? task.requester.name : '';
    },
    // Etiqueta del consecutivo: T001, T012… (relleno a 3 dígitos).
    seqLabel(n) {
      if (!n) return '';
      return `T${String(n).padStart(3, '0')}`;
    },
    // Color del folio por estado (tonos claros): verde concluida, rojo atrasada,
    // azul en tiempo.
    seqClass(task) {
      if (task.status === 'done') return 'text-green-400 dark:text-green-300';
      if (this.isOverdue(task)) return 'text-red-400 dark:text-red-300';
      return 'text-woot-400 dark:text-woot-300';
    },
    // Renderiza el markdown de la descripción a HTML seguro (mismo formateador
    // que usan las notas de contacto).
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
    // `datetime-local` necesita `YYYY-MM-DDTHH:mm` en hora local, no el ISO UTC.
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
    isOverdue(task) {
      return (
        task.status === 'pending' &&
        task.due_at &&
        new Date(task.due_at) < new Date()
      );
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col min-h-0 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
  >
    <!-- Plan Actividad del caso — sin renglón de título ni buscador: el botón
         «Nueva tarea» está junto a las sub-pestañas de Pendientes (TicketDetail). -->
    <div v-if="isLoading && !tasks.length" class="py-2 text-sm text-slate-400">
      {{ $t('CASE_TICKETS.TASKS.LOADING') }}
    </div>
    <div
      v-else-if="!(only === 'recurring' ? recurringRows.length : tasks.length)"
      class="py-2 text-sm text-slate-400 dark:text-slate-500"
    >
      {{ emptyText() }}
    </div>
    <div
      v-else-if="!sortedTasks.length"
      class="py-2 text-sm text-slate-400 dark:text-slate-500"
    >
      {{ $t('CASE_TICKETS.TASKS.NO_MATCHES') }}
    </div>

    <!-- Tabla nativa de Chatwoot (vue-easytable). `fixed-header` + `max-height`
         hacen que scrolleen solo las filas; el pie queda siempre abajo. -->
    <div v-else class="flex-1 min-h-0 tasks-table-wrap">
      <VeTable
        fixed-header
        max-height="100%"
        row-key-field-name="id"
        :scroll-width="tableWidth"
        :columns="columns"
        :table-data="paginatedTasks"
        :event-custom-option="eventCustomOption"
        :sort-option="sortOption"
        :border-around="false"
      />
    </div>

    <!-- Paginación: componente estándar de Chatwoot, igual que en Seguimientos.
         Se queda abajo aunque haya una sola tarea (solo desaparece con cero). -->
    <TableFooter
      v-if="sortedTasks.length"
      :current-page="currentPage"
      :total-count="sortedTasks.length"
      :page-size="perPage"
      class="flex-shrink-0 !px-0 border-t border-slate-75 dark:border-slate-700"
      @pageChange="changePage"
    />

    <!-- Plan-Plantilla-Tareas-Etapa — tareas de las siguientes etapas (todavía
         no son tareas del caso: nacen al entrar a cada etapa). -->
    <div
      v-if="stagePlan.upcoming.length"
      class="flex flex-col flex-shrink-0 gap-2 pt-3 mt-3 border-t border-slate-75 dark:border-slate-700"
    >
      <p class="m-0 text-xs font-semibold text-slate-500 dark:text-slate-400">
        {{ $t('CASE_TICKETS.TASKS.STAGE.UPCOMING') }}
        <span class="font-normal">
          · {{ $t('CASE_TICKETS.TASKS.STAGE.UPCOMING_HINT') }}
        </span>
      </p>
      <div
        v-for="stage in stagePlan.upcoming"
        :key="stage.id"
        class="flex flex-col gap-1"
      >
        <span class="text-xs font-medium text-slate-600 dark:text-slate-300">
          {{ stage.label }}
        </span>
        <ul class="flex flex-col gap-0.5 p-0 m-0 list-none">
          <li
            v-for="(t, i) in stage.tasks"
            :key="i"
            class="flex items-center gap-1.5 text-xs text-slate-400 dark:text-slate-500"
          >
            <fluent-icon icon="checkmark-circle" size="12" />
            <span>{{ t.title }}</span>
            <span
              v-if="t.required"
              class="text-[10px] text-slate-400 dark:text-slate-500"
            >
              · {{ $t('CASE_TICKETS.TASKS.STAGE.REQUIRED') }}
            </span>
          </li>
        </ul>
      </div>
    </div>

    <!-- Modal de alta / edición -->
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
              : isEditing
              ? $t('CASE_TICKETS.TASKS.MODAL.EDIT_TITLE')
              : $t('CASE_TICKETS.TASKS.MODAL.NEW_TITLE')
          "
          :header-content="modalDescription"
        />

        <!-- Compacto: campos cortos lado a lado, editor bajo; cabe sin scroll. -->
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

          <!-- Quién la hace · Solicitante · Responsable (la del cliente no lleva responsable).
               El solicitante es fijo si la tarea ya lo tiene; si no (antigua), se elige. -->
          <div class="grid grid-cols-3 gap-3">
            <label class="block">
              <span class="field-label">{{ $t('CLIENT_TASKS.WHO') }}</span>
              <select v-model="form.audience" :disabled="viewing">
                <option v-for="a in audiences" :key="a" :value="a">
                  {{ $t(`CLIENT_TASKS.AUDIENCE.${a}`) }}
                </option>
              </select>
              <span class="field-hint">{{
                $t(`CLIENT_TASKS.AUDIENCE_HINT.${form.audience}`)
              }}</span>
            </label>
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
            <label v-if="form.audience !== 'client'" class="block">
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
          <div
            v-if="form.audience === 'client'"
            class="flex flex-wrap items-center gap-x-4 gap-y-1 -mt-1"
          >
            <label class="flex items-center gap-2">
              <input
                v-model="form.requires_file"
                type="checkbox"
                class="!h-auto"
                :disabled="viewing"
              />
              <span class="text-sm text-slate-700 dark:text-slate-200">{{
                $t('CLIENT_TASKS.REQUIRES_FILE')
              }}</span>
            </label>
            <label v-if="!editingId" class="flex items-center gap-2">
              <input
                v-model="form.notify_client"
                type="checkbox"
                class="!h-auto"
              />
              <span class="text-sm text-slate-700 dark:text-slate-200">{{
                $t('CLIENT_TASKS.NOTIFY')
              }}</span>
            </label>
          </div>

          <!-- OJO: contenedor <div>, NO <label>. El editor incluye un
               <input type=file> oculto; si estuviera dentro de un <label>,
               cualquier click reenviaría al input y abriría "adjuntar archivo". -->
          <div class="block">
            <div class="flex flex-wrap items-center gap-2 mb-1">
              <span class="field-label !mb-0">{{
                $t('CASE_TICKETS.TASKS.MODAL.DESCRIPTION_LABEL')
              }}</span>
              <!-- Escritura asistida por Dali (mixin caseAiWriter), en la misma línea. -->
              <template v-if="!viewing && aiEnabled">
                <woot-button
                  type="button"
                  size="tiny"
                  variant="clear"
                  color-scheme="secondary"
                  icon="wand"
                  class="ml-auto"
                  :is-loading="aiLoading === 'fix_spelling_grammar'"
                  :disabled="!form.description.trim() || !!aiLoading"
                  @click="aiImprove('fix_spelling_grammar')"
                >
                  {{ $t('CASE_TICKETS.AI.FIX') }}
                </woot-button>
                <woot-button
                  type="button"
                  size="tiny"
                  variant="clear"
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
              </template>
            </div>
            <!-- Editor enriquecido, montado igual que en Respuestas predefinidas. -->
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
            <!-- Solo lectura: se muestra el formato ya renderizado. -->
            <div
              v-else
              class="prose-note p-2 text-sm border rounded-md border-slate-200 dark:border-slate-600 text-slate-700 dark:text-slate-100"
              v-html="formatMarkdown(form.description) || '—'"
            />
          </div>

          <!-- Vence · Programada para · Prioridad · Duración · Estado, en una línea. El estado
               también se cambia desde la fila con «Completar»; aquí además se reabre. -->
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
          <p
            v-if="plannedLate"
            class="m-0 -mt-1 text-xs text-amber-700 dark:text-amber-300"
          >
            {{ $t('CASE_TICKETS.TASKS.MODAL.PLANNED_AFTER_DUE') }}
          </p>

          <!-- Tareas que se repiten: solo al crear y si la hace el equipo (no el cliente). -->
          <template v-if="!isEditing && !viewing && form.audience !== 'client'">
            <RecurrenceFields v-if="repeats" v-model="recurrence">
              <template #before>
                <label
                  class="flex items-center gap-2 text-sm ltr:mr-1 rtl:ml-1"
                >
                  <input v-model="repeats" type="checkbox" class="!m-0" />
                  {{ $t('CASE_TICKETS.TASKS.MODAL.REPEATS') }}
                </label>
              </template>
            </RecurrenceFields>
            <label v-else class="flex items-center gap-2 text-sm w-fit">
              <input v-model="repeats" type="checkbox" class="!m-0" />
              {{ $t('CASE_TICKETS.TASKS.MODAL.REPEATS') }}
            </label>
          </template>
          <p
            v-if="form.status === 'cancelled' && form.cancel_reason"
            class="m-0 -mt-1 text-xs text-slate-500 dark:text-slate-400"
          >
            {{ form.cancel_reason }}
          </p>

          <!-- Hito del proyecto (P2) y obligatoria para la etapa, en una sola línea. -->
          <div
            v-if="allowMilestones || (stagePlan.current && !form.documentation)"
            class="flex flex-wrap items-center gap-x-5 gap-y-1"
          >
            <label v-if="allowMilestones" class="flex items-center gap-2">
              <input
                v-model="form.milestone"
                type="checkbox"
                class="!h-auto"
                :disabled="viewing"
              />
              <span class="text-sm text-slate-700 dark:text-slate-200">
                {{ $t('CASE_TICKETS.TASKS.MILESTONE_LABEL') }}
              </span>
              <span class="text-xs text-slate-400 dark:text-slate-500">
                {{ $t('CASE_TICKETS.TASKS.MILESTONE_HINT') }}
              </span>
            </label>
            <label
              v-if="stagePlan.current && !form.documentation"
              class="flex items-center gap-2"
            >
              <input
                v-model="form.required"
                type="checkbox"
                class="!h-auto"
                :disabled="viewing"
              />
              <span class="text-sm text-slate-700 dark:text-slate-200">
                {{ $t('CASE_TICKETS.TASKS.STAGE.REQUIRED_LABEL') }}
              </span>
              <span class="text-xs text-slate-400 dark:text-slate-500">
                {{
                  $t('CASE_TICKETS.TASKS.STAGE.REQUIRED_FORM_HINT', {
                    stage: stagePlan.current.label,
                  })
                }}
              </span>
            </label>
          </div>

          <!-- Tareas con el cliente — lo que hizo en su portal; responderle o regresarla. -->
          <ClientTaskEntries
            v-if="editingId && form.audience === 'client'"
            :key="`entries-${editingId}`"
            :ticket-id="ticketId"
            :task-id="editingId"
            :status="form.status"
            :readonly="isFrozen"
            @changed="onClientReturned"
          />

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

    <!-- @tickets_cases F5 (§11.2) — reuniones huérfanas al completar la tarea.
         Se muestran SIEMPRE antes de tocar nada, y el aviso de que cancelar no
         se deshace va explícito, no implícito. -->
    <woot-modal
      v-if="orphanFor"
      :show="!!orphanFor"
      :on-close="closeOrphanDialog"
      size="medium"
    >
      <div class="flex flex-col h-auto overflow-auto">
        <woot-modal-header
          :header-title="$t('CASE_TICKETS.TASKS.ORPHAN_MEETINGS.TITLE')"
          :header-content="
            $t('CASE_TICKETS.TASKS.ORPHAN_MEETINGS.DESC', {
              count: orphanMeetings.length,
              task: orphanFor.title,
            })
          "
        />
        <div class="flex flex-col self-stretch w-full gap-3 pb-8">
          <ul class="m-0 list-none">
            <li
              v-for="m in orphanMeetings"
              :key="m.id"
              class="flex items-center gap-2 py-1 text-sm text-slate-700 dark:text-slate-200"
            >
              <span
                class="font-mono text-xs font-semibold text-slate-400 dark:text-slate-500"
                >{{ m.folio }}</span
              >
              <span class="truncate">{{ m.title }}</span>
              <span class="text-xs text-slate-500 dark:text-slate-400">{{
                formatDate(m.starts_at)
              }}</span>
            </li>
          </ul>

          <label class="flex items-center gap-2 m-0">
            <input v-model="cancelOrphans" type="checkbox" class="m-0" />
            <span class="text-sm text-slate-700 dark:text-slate-200">{{
              $t('CASE_TICKETS.TASKS.ORPHAN_MEETINGS.CANCEL_LABEL')
            }}</span>
          </label>

          <p
            v-if="cancelOrphans"
            class="flex items-center gap-1 m-0 text-xs text-amber-700 dark:text-amber-300"
          >
            <fluent-icon icon="info" size="14" />
            {{ $t('CASE_TICKETS.TASKS.ORPHAN_MEETINGS.IRREVERSIBLE') }}
          </p>

          <div class="flex items-center justify-end gap-2">
            <woot-button
              variant="clear"
              type="button"
              @click="closeOrphanDialog"
            >
              {{ $t('CASE_TICKETS.TASKS.ORPHAN_MEETINGS.CANCEL') }}
            </woot-button>
            <woot-button
              :is-loading="isCompletingWithMeetings"
              type="button"
              @click="confirmComplete"
            >
              {{ $t('CASE_TICKETS.TASKS.ORPHAN_MEETINGS.CONFIRM') }}
            </woot-button>
          </div>
        </div>
      </div>
    </woot-modal>

    <!-- Confirmación de borrado (modal estándar de Chatwoot) -->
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
         tarea, según su estado; abajo de la línea, lo que se consulta. Posición
         FIJA calculada con su tamaño real (rowMenuMixin): abre hacia arriba si no cabe. -->
    <div
      v-if="rowMenu"
      v-on-clickaway="closeRowMenu"
      class="js-row-menu fixed z-[9999] w-56 p-1 bg-white border rounded-md shadow-xl dark:bg-slate-800 border-slate-50 dark:border-slate-700"
      :style="rowMenuStyle()"
    >
      <!-- «Tareas que se repiten»: el renglón es la serie (y su tarea de hoy, si tiene). -->
      <WootDropdownMenu v-if="only === 'recurring'">
        <WootDropdownItem
          v-if="!rowMenu.row.placeholder && canReportProgress(rowMenu.row)"
        >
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
        <template v-if="canChangeSeries(rowMenu.row.rec)">
          <WootDropdownItem>
            <woot-button
              variant="clear"
              color-scheme="secondary"
              size="small"
              icon="edit"
              @click="menuSeries('edit')"
            >
              {{ $t('CASE_TICKETS.TASKS.MENU.EDIT') }}
            </woot-button>
          </WootDropdownItem>
          <WootDropdownItem>
            <woot-button
              variant="clear"
              color-scheme="secondary"
              size="small"
              :icon="seriesToggleIcon(rowMenu.row.rec)"
              @click="menuSeries('toggle')"
            >
              {{
                rowMenu.row.rec.status === 'paused'
                  ? $t('CASE_TICKETS.TASKS.RECURRING.RESUME')
                  : $t('CASE_TICKETS.TASKS.RECURRING.PAUSE')
              }}
            </woot-button>
          </WootDropdownItem>
          <WootDropdownItem>
            <woot-button
              variant="clear"
              color-scheme="alert"
              size="small"
              icon="delete"
              @click="menuSeries('end')"
            >
              {{ $t('CASE_TICKETS.TASKS.DELETE') }}
            </woot-button>
          </WootDropdownItem>
        </template>
        <WootDropdownDivider />
        <WootDropdownItem>
          <woot-button
            variant="clear"
            color-scheme="secondary"
            size="small"
            icon="document-list-clock"
            @click="menuSeries('history')"
          >
            {{ $t('TASK_HISTORY.MENU') }}
          </woot-button>
        </WootDropdownItem>
      </WootDropdownMenu>
      <WootDropdownMenu v-else>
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
        <!-- Agendar: una sesión de trabajo ligada (la tarea se queda; puede tener varias). -->
        <WootDropdownItem v-if="rowMenu.row.status === 'pending'">
          <woot-button
            variant="clear"
            color-scheme="secondary"
            size="small"
            icon="calendar"
            @click="menuAddMeeting"
          >
            {{ $t('CASE_TICKETS.TASKS.MENU.ADD_MEETING') }}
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
        <WootDropdownItem v-if="canMoveToAgenda(rowMenu.row)">
          <woot-button
            variant="clear"
            color-scheme="secondary"
            size="small"
            icon="calendar-clock"
            @click="menuMoveToAgenda"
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
    <ScheduleTaskModal
      :show="!!scheduleTarget"
      :task="scheduleTarget"
      :busy="scheduleBusy"
      :error="scheduleError"
      @close="scheduleTarget = null"
      @submit="submitMoveToAgenda"
    />
    <CancelItemModal
      :show="!!cancelTarget"
      :item="cancelTarget"
      kind="task"
      :busy="cancelBusy"
      :error="cancelError"
      @close="cancelTarget = null"
      @submit="submitCancel"
    />
    <TaskReportModal
      :item="reportItem"
      @close="closeReport"
      @reported="onReported"
    />
    <TaskHistoryModal
      v-if="historyTaskId"
      show
      :task-id="historyTaskId"
      :actions="isFrozen ? [] : ['progress', 'note', 'schedule', 'complete']"
      @close="historyTaskId = null"
      @action="onHistoryAction"
    />
    <RecurrenceEditModal
      v-if="editingSeries"
      :recurrence="editingSeries"
      @close="editingSeries = null"
      @saved="onSeriesSaved"
    />
    <CaseRecurrenceHistory
      v-if="seriesHistory"
      :recurrence="seriesHistory"
      :tasks="tasks.filter(t => t.task_recurrence_id === seriesHistory.id)"
      @close="seriesHistory = null"
      @openTask="openSeriesTask"
    />
  </div>
</template>

<style lang="scss" scoped>
// Mismos ajustes que usan las otras tablas del fork: celdas compactas y
// cabecera en minúscula-mini. El resto del tema (colores claro/oscuro) sale del
// global `_woot-tables.scss`.
.tasks-table-wrap {
  overflow: hidden;
}

.tasks-table-wrap::v-deep {
  // VeTable mete un div `.ve-table` entre el wrapper y el contenedor scrolleable.
  // Sin altura definida aquí, el `max-height: 100%` del contenedor no resuelve
  // (porcentaje contra `auto`) y la tabla se desborda de la card en vez de
  // scrollear. Con esto la cadena de alturas queda completa.
  .ve-table {
    height: 100%;
  }

  .ve-table-header-th {
    padding: var(--space-small) var(--space-one) !important;
    font-size: var(--font-size-mini) !important;
  }

  // Centrado vertical: las filas tienen alturas distintas (la tarea puede traer
  // descripción, el estado fecha + autor). Con `top` los textos de una sola
  // línea quedaban pegados arriba y la fila se leía desalineada.
  .ve-table-body-td {
    padding: var(--space-small) var(--space-one) !important;
    vertical-align: middle;
  }

  .button-wrapper {
    @apply flex flex-row gap-1;
  }
}

// Buscador de la tabla: input con lupa a la izquierda, estilo Chatwoot.
.filter-search {
  @apply w-full py-1.5 pl-8 pr-7 text-sm bg-white border rounded-md outline-none
    border-slate-100 dark:border-slate-600 dark:bg-slate-900
    text-slate-700 dark:text-slate-100;

  &::placeholder {
    @apply text-slate-400 dark:text-slate-500;
  }

  &:focus {
    @apply border-woot-500;
  }
}

// Editor enriquecido dentro del modal: caja con borde, barra de formato pegada
// arriba con separador (SIN margen negativo, que era lo que la hacía sobresalir
// por encima del borde) y contenido con su propio padding.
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

// Formulario compacto de la tarea: etiquetas chicas, campos de 36 px y sin margen abajo.
.task-form {
  .field-label {
    @apply block mb-1 text-xs font-medium text-slate-600 dark:text-slate-300;
  }

  .field-hint {
    @apply block mt-0.5 text-[11px] leading-tight text-slate-500 dark:text-slate-400;
  }

  input[type='text'],
  input[type='date'] {
    @apply h-9 py-1 px-2 mb-0 text-sm;
  }

  // La flecha del select es su fondo: se deja espacio a la derecha para verla.
  select {
    @apply h-9 py-1 pl-2 pr-8 mb-0 text-sm;
  }

  input[type='checkbox'] {
    @apply mb-0;
  }
}

// Markdown renderizado (celda de la tabla y modo lectura): recupera viñetas y
// márgenes que el reset de Tailwind quita.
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
