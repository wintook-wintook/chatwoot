<!--
  «Pendientes» del contacto o de la organización (2026-12-11; antes «Servicio › Tareas», que mezclaba la lista
  con el historial). Igual que «Pendientes» del caso:
    · arriba, la línea de qué onda (ClientPendingLine) y «+ Nueva tarea» (QuickTaskModal con el cliente puesto);
    · Tareas · Agendadas · Esperando al cliente · Se repiten, cada una con su cuenta;
    · las tareas por urgencia: vencidas, hoy, próximas y sin fecha, con Concluir (pide el reporte de cierre),
      Reportar avance, Posponer (mañana / la próxima semana: mueve la fecha) y Abrir el caso;
    · en la organización junta lo de sus contactos, con «Contacto:» para ver solo uno;
    · lo concluido, cerrado de entrada al final (en la organización vive en su Bitácora: showHistory=false).
  Las consultas son las de la bandeja (case_tasks con contact_id/organization_id) y el rol ya acota en el servidor.
-->
<script>
import CaseTasksAPI from 'dashboard/api/caseTasks';
import QuickTasksAPI from 'dashboard/api/quickTasks';
import TaskRecurrencesAPI from 'dashboard/api/taskRecurrences';
import { useAlert } from 'dashboard/composables';
import { addDays, localDay } from 'dashboard/helper/caseTaskPriority';
import { describeRecurrence } from 'dashboard/components/recurrence/recurrence';
import Spinner from 'shared/components/Spinner.vue';
import TaskReportsList from 'dashboard/views/gestorTickets/tasks/TaskReportsList.vue';
import TaskHistoryModal from 'dashboard/views/gestorTickets/tasks/TaskHistoryModal.vue';
import TaskReportModal from 'dashboard/views/gestorTickets/tasks/TaskReportModal.vue';
import QuickTaskModal from 'dashboard/views/gestorTickets/tasks/QuickTaskModal.vue';
import taskReportFlow from 'dashboard/mixins/taskReportFlow';
import ClientPendingLine from './ClientPendingLine.vue';

const MAX_PAGES = 8; // 25 por página: hasta 200 pendientes de un cliente
const BUCKETS = ['overdue', 'today', 'upcoming', 'no_due'];
const endOfDayIso = day => new Date(`${day}T23:59:59`).toISOString();

export default {
  name: 'ContactTasksTab',
  components: {
    Spinner,
    TaskReportsList,
    TaskHistoryModal,
    TaskReportModal,
    QuickTaskModal,
    ClientPendingLine,
  },
  mixins: [taskReportFlow],
  props: {
    contactId: { type: Number, default: null },
    organizationId: { type: Number, default: null },
    // El contacto o la organización completos, para «+ Nueva tarea» (que ya salgan puestos).
    contactRecord: { type: Object, default: null },
    organizationRecord: { type: Object, default: null },
    // En la organización: sus contactos, para «Contacto:».
    contacts: { type: Array, default: () => [] },
    // Lo concluido al final (en la organización va en la Bitácora).
    showHistory: { type: Boolean, default: true },
  },
  emits: ['summary'],
  data() {
    return {
      view: 'tasks',
      rows: [],
      series: [],
      summary: null,
      loading: true,
      contactFilter: '',
      historyTaskId: null,
      historyOpen: false,
      busyId: null,
      postponeId: null,
      showNew: false,
      newRepeat: false,
    };
  },
  computed: {
    filters() {
      return {
        contact_id: this.contactId || this.contactFilter || undefined,
        organization_id: this.organizationId || undefined,
      };
    },
    // QuickTaskModal: el cliente ya puesto.
    presetContact() {
      if (this.contactId) return this.contactRecord || { id: this.contactId };
      const picked = this.contacts.find(
        c => String(c.id) === String(this.contactFilter)
      );
      return picked || null;
    },
    presetOrganization() {
      if (!this.organizationId) return null;
      const org = this.organizationRecord || {};
      return { id: this.organizationId, name: org.name || '' };
    },
    ourTasks() {
      return this.rows.filter(
        r => r.item_type === 'task' && r.audience !== 'client'
      );
    },
    clientTasks() {
      return this.rows.filter(
        r => r.item_type === 'task' && r.audience === 'client'
      );
    },
    meetings() {
      return this.rows
        .filter(r => r.item_type === 'meeting')
        .sort((a, b) => new Date(a.starts_at) - new Date(b.starts_at));
    },
    groups() {
      const today = localDay();
      const now = new Date();
      const byBucket = { overdue: [], today: [], upcoming: [], no_due: [] };
      this.ourTasks.forEach(task => {
        if (!task.due_at) byBucket.no_due.push(task);
        else if (new Date(task.due_at) < now) byBucket.overdue.push(task);
        else if (localDay(new Date(task.due_at)) === today)
          byBucket.today.push(task);
        else byBucket.upcoming.push(task);
      });
      return BUCKETS.filter(key => byBucket[key].length).map(key => ({
        key,
        rows: byBucket[key].sort(
          (a, b) => new Date(a.due_at || 0) - new Date(b.due_at || 0)
        ),
      }));
    },
    views() {
      const list = [
        { key: 'tasks', icon: 'checkmark-circle', count: this.ourTasks.length },
        {
          key: 'meetings',
          icon: 'calendar-clock',
          count: this.meetings.length,
        },
        {
          key: 'client',
          icon: 'person',
          count: this.clientTasks.length,
        },
        {
          key: 'recurring',
          icon: 'arrow-clockwise',
          count: this.series.length,
        },
      ];
      // «Esperando al cliente» solo si hay algo (casi siempre no aplica).
      return list.filter(v => v.key !== 'client' || v.count > 0);
    },
  },
  watch: {
    contactId: 'fetch',
    organizationId: 'fetch',
    contactFilter: 'fetch',
  },
  mounted() {
    this.fetch();
    this.$emitter.on('agendaChanged', this.fetch);
    this.$emitter.on('taskReportsChanged', this.fetchSummary);
  },
  beforeDestroy() {
    this.$emitter.off('agendaChanged', this.fetch);
    this.$emitter.off('taskReportsChanged', this.fetchSummary);
  },
  methods: {
    t(key, params) {
      return this.$t(`CONTACT_PAGE.PENDING.${key}`, params);
    },
    async fetch() {
      this.loading = true;
      try {
        const [rows, series] = await Promise.all([
          this.fetchRows(),
          TaskRecurrencesAPI.list(this.filters)
            .then(({ data }) => data.task_recurrences || [])
            .catch(() => []),
          this.fetchSummary(),
        ]);
        this.rows = rows;
        this.series = series;
      } catch {
        this.rows = [];
      } finally {
        this.loading = false;
      }
    },
    // Todas las pendientes (la bandeja pagina de 25 en 25).
    async fetchRows() {
      let all = [];
      for (let page = 1; page <= MAX_PAGES; page += 1) {
        // eslint-disable-next-line no-await-in-loop
        const { data } = await CaseTasksAPI.getMine({
          ...this.filters,
          assignee_id: 'all',
          page,
        });
        all = all.concat(data.case_tasks || []);
        const total = (data.meta && data.meta.count) || 0;
        if (all.length >= total || !(data.case_tasks || []).length) break;
      }
      return all;
    },
    async fetchSummary() {
      try {
        const { data } = await CaseTasksAPI.clientPending(this.filters);
        this.summary = data.pending;
        this.$emit('summary', data.pending);
      } catch {
        this.summary = null;
      }
    },
    when(row) {
      const meeting = row.item_type === 'meeting';
      const at = meeting ? row.starts_at : row.due_at;
      if (!at) return this.t('NO_DUE');
      const options = { day: 'numeric', month: 'short' };
      if (meeting) {
        options.hour = '2-digit';
        options.minute = '2-digit';
      }
      return new Date(at).toLocaleString(undefined, options);
    },
    who(row) {
      const person = row.item_type === 'meeting' ? row.organizer : row.assignee;
      return (person && person.name) || this.t('NO_ASSIGNEE');
    },
    // En la organización, de qué contacto es (si no es el que se está viendo).
    clientOf(row) {
      if (this.contactId) return '';
      return (row.contact && row.contact.name) || '';
    },
    caseLabel(row) {
      return row.case_ticket
        ? `${row.case_ticket.folio} · ${row.case_ticket.title}`
        : this.t('NO_CASE');
    },
    meetingPast(row) {
      return new Date(row.starts_at) < new Date();
    },
    openCase(row) {
      if (!row.case_ticket) return;
      this.$router.push({
        name: 'gestorTickets_detail',
        params: {
          accountId: this.$route.params.accountId,
          id: row.case_ticket.id,
        },
      });
    },
    openRow(row) {
      if (row.item_type === 'task') this.historyTaskId = row.id;
      else this.openCase(row);
    },
    saveTask(task, data) {
      return task.case_ticket
        ? CaseTasksAPI.updateTask(task.case_ticket.id, task.id, data)
        : QuickTasksAPI.update(task.id, data);
    },
    // ✓ Concluir: con su reporte de cierre, como en Mi día (las del cliente no llevan).
    complete(task) {
      if (this.busyId) return;
      if (task.report_required === false) {
        this.finishComplete(task);
        return;
      }
      this.askReport({ type: 'task', id: task.id, title: task.title }, () =>
        this.finishComplete(task)
      );
    },
    async finishComplete(task) {
      this.busyId = task.id;
      try {
        await this.saveTask(task, { status: 'done' });
        useAlert(this.t('COMPLETED', { task: task.title }));
        this.fetch();
      } catch (error) {
        useAlert(this.errorText(error));
        return false; // el reporte ya está mandado: al reintentar no se vuelve a pedir
      } finally {
        this.busyId = null;
      }
      return true;
    },
    reportProgress(task) {
      this.$emitter.emit('topbar:reportProgress', {
        id: task.id,
        title: task.title,
        sequence: task.sequence,
        case_ticket_id: task.case_ticket ? task.case_ticket.id : null,
        case_folio: task.case_ticket ? task.case_ticket.folio : null,
      });
    },
    // Posponer: mueve la fecha (mañana o en 7 días). Para «búscame en enero» se concluye o se edita la fecha.
    async postpone(task, days) {
      this.postponeId = null;
      this.busyId = task.id;
      try {
        await this.saveTask(task, {
          due_at: endOfDayIso(addDays(localDay(), days)),
        });
        useAlert(this.t('POSTPONED', { task: task.title }));
        this.fetch();
      } catch (error) {
        useAlert(this.errorText(error));
      } finally {
        this.busyId = null;
      }
    },
    async remind(task) {
      this.busyId = task.id;
      try {
        const { data } = await CaseTasksAPI.remindClient(task.id);
        useAlert(
          data.sent
            ? this.$t('CASE_TICKETS.TASKS.MY_DAY.CLIENT.REMINDED')
            : this.$t(
                `CASE_TICKETS.TASKS.MY_DAY.CLIENT.NOT_SENT.${data.reason}`
              )
        );
      } catch {
        useAlert(this.$t('CASE_TICKETS.TASKS.MY_DAY.CLIENT.NOT_SENT.error'));
      } finally {
        this.busyId = null;
      }
    },
    errorText(error) {
      const message =
        error && error.response && error.response.data
          ? error.response.data.error
          : '';
      return (
        (Array.isArray(message) ? message.join(', ') : message) ||
        this.t('SAVE_ERROR')
      );
    },
    openNew() {
      this.newRepeat = this.view === 'recurring';
      this.showNew = true;
    },
    // «Cada semana: lunes · C-0012 · Ana»
    seriesLine(rec) {
      return [
        describeRecurrence(rec, this),
        rec.case_ticket && rec.case_ticket.folio,
        rec.assignee && rec.assignee.name,
      ]
        .filter(Boolean)
        .join(' · ');
    },
    seriesNext(rec) {
      if (!rec.next_on) return '';
      return new Date(`${rec.next_on}T12:00:00`).toLocaleDateString(undefined, {
        day: 'numeric',
        month: 'short',
      });
    },
    onHistoryAction({ kind, task }) {
      if (kind !== 'progress') return;
      this.reportProgress({
        ...task,
        case_ticket: task.case
          ? { id: task.case.id, folio: task.case.folio }
          : null,
      });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-3" data-test="client-pending">
    <ClientPendingLine v-if="summary" :summary="summary" :clickable="false" />

    <!-- Tareas · Agendadas · Esperando al cliente · Se repiten, y «+ Nueva tarea» -->
    <div class="flex flex-wrap items-center gap-2">
      <div
        class="flex flex-wrap p-0.5 rounded-lg bg-slate-100 dark:bg-slate-700/50 gap-0.5"
      >
        <button
          v-for="item in views"
          :key="item.key"
          type="button"
          class="flex items-center gap-1.5 px-3 py-1.5 text-sm font-medium rounded-md"
          :class="
            view === item.key
              ? 'bg-white dark:bg-slate-800 text-woot-600 dark:text-woot-300 shadow-sm'
              : 'text-slate-500 dark:text-slate-400 hover:text-slate-700 dark:hover:text-slate-200'
          "
          :data-test="`pending-view-${item.key}`"
          @click="view = item.key"
        >
          <fluent-icon :icon="item.icon" size="14" />
          {{ t(`VIEWS.${item.key.toUpperCase()}`) }}
          <span class="text-xs text-slate-400">{{ item.count }}</span>
        </button>
      </div>
      <select
        v-if="organizationId && contacts.length > 1"
        v-model="contactFilter"
        class="!mb-0 !w-auto max-w-[14rem] text-sm"
        data-test="pending-contact-filter"
      >
        <option value="">{{ t('ALL_CONTACTS') }}</option>
        <option v-for="c in contacts" :key="c.id" :value="c.id">
          {{ c.name }}
        </option>
      </select>
      <woot-button
        class="ltr:ml-auto rtl:mr-auto"
        size="small"
        icon="add"
        data-test="pending-new"
        @click="openNew"
      >
        {{ view === 'recurring' ? t('NEW_RECURRING') : t('NEW') }}
      </woot-button>
    </div>

    <Spinner v-if="loading && !rows.length" />

    <!-- Tareas por urgencia -->
    <template v-else-if="view === 'tasks'">
      <p
        v-if="!groups.length"
        class="py-6 m-0 text-sm text-center text-slate-500 dark:text-slate-400"
      >
        {{ t('EMPTY.tasks') }}
      </p>
      <section v-for="group in groups" :key="group.key">
        <h4
          class="mb-1.5 text-xs font-semibold tracking-wide uppercase"
          :class="
            group.key === 'overdue'
              ? 'text-red-600 dark:text-red-400'
              : 'text-slate-500 dark:text-slate-400'
          "
        >
          {{ t(`BUCKETS.${group.key}`, { n: group.rows.length }) }}
        </h4>
        <ul
          class="p-0 m-0 list-none bg-white border divide-y rounded-lg dark:bg-slate-900 border-slate-75 dark:border-slate-700 divide-slate-50 dark:divide-slate-800"
        >
          <li
            v-for="row in group.rows"
            :key="row.id"
            class="flex flex-wrap items-center gap-x-3 gap-y-1 px-3 py-2"
            :data-test="`pending-task-${row.id}`"
          >
            <button
              type="button"
              class="flex flex-col items-start flex-1 min-w-[12rem] text-left"
              @click="openRow(row)"
            >
              <span
                class="text-sm font-medium text-slate-800 dark:text-slate-100 hover:underline"
              >
                <fluent-icon
                  v-if="row.recurring"
                  icon="arrow-clockwise"
                  size="12"
                  class="inline mr-0.5 text-slate-400"
                />
                {{ row.title }}
              </span>
              <span class="text-xs text-slate-500 dark:text-slate-400">
                {{ caseLabel(row) }}
                <template v-if="clientOf(row)"> · {{ clientOf(row) }}</template>
                · {{ who(row) }}
              </span>
            </button>
            <span
              class="text-sm whitespace-nowrap"
              :class="
                group.key === 'overdue'
                  ? 'text-red-600 dark:text-red-400 font-medium'
                  : 'text-slate-600 dark:text-slate-300'
              "
            >
              {{ when(row) }}
            </span>
            <span class="relative flex items-center gap-1">
              <woot-button
                size="tiny"
                variant="clear"
                color-scheme="secondary"
                icon="clipboard"
                :title="$t('TASK_REPORT.PROGRESS')"
                @click="reportProgress(row)"
              />
              <woot-button
                size="tiny"
                variant="clear"
                color-scheme="secondary"
                icon="snooze"
                :title="t('POSTPONE')"
                data-test="pending-postpone"
                @click="postponeId = postponeId === row.id ? null : row.id"
              />
              <woot-button
                v-if="row.case_ticket"
                size="tiny"
                variant="clear"
                color-scheme="secondary"
                icon="open"
                :title="t('OPEN_CASE')"
                @click="openCase(row)"
              />
              <woot-button
                size="tiny"
                variant="smooth"
                color-scheme="secondary"
                icon="checkmark"
                :title="t('COMPLETE')"
                :is-loading="busyId === row.id"
                :disabled="!!busyId"
                data-test="pending-complete"
                @click="complete(row)"
              />
              <div
                v-if="postponeId === row.id"
                class="absolute right-0 z-10 flex flex-col py-1 bg-white border rounded-md shadow-lg top-full w-44 dark:bg-slate-800 border-slate-100 dark:border-slate-700"
              >
                <button
                  v-for="days in [1, 7]"
                  :key="days"
                  type="button"
                  class="px-3 py-1.5 text-sm text-left hover:bg-slate-50 dark:hover:bg-slate-700"
                  @click="postpone(row, days)"
                >
                  {{ days === 1 ? t('TOMORROW') : t('NEXT_WEEK') }}
                </button>
              </div>
            </span>
          </li>
        </ul>
      </section>
    </template>

    <!-- Agendadas: lo que viene; las pasadas sin reporte, en rojo -->
    <template v-else-if="view === 'meetings'">
      <p
        v-if="!meetings.length"
        class="py-6 m-0 text-sm text-center text-slate-500 dark:text-slate-400"
      >
        {{ t('EMPTY.meetings') }}
      </p>
      <ul
        v-else
        class="p-0 m-0 list-none bg-white border divide-y rounded-lg dark:bg-slate-900 border-slate-75 dark:border-slate-700 divide-slate-50 dark:divide-slate-800"
      >
        <li
          v-for="row in meetings"
          :key="`m-${row.id}`"
          class="flex flex-wrap items-center gap-x-3 gap-y-1 px-3 py-2"
        >
          <fluent-icon icon="calendar-clock" size="16" class="text-slate-400" />
          <span class="flex flex-col flex-1 min-w-[12rem]">
            <span
              class="text-sm font-medium text-slate-800 dark:text-slate-100"
            >
              {{ row.title }}
            </span>
            <span class="text-xs text-slate-500 dark:text-slate-400">
              {{ caseLabel(row) }}
              <template v-if="clientOf(row)"> · {{ clientOf(row) }}</template>
              · {{ who(row) }}
            </span>
          </span>
          <span
            class="text-sm whitespace-nowrap"
            :class="
              meetingPast(row)
                ? 'text-red-600 dark:text-red-400'
                : 'text-slate-600 dark:text-slate-300'
            "
          >
            {{ when(row) }}
            <template v-if="meetingPast(row)"> · {{ t('NO_REPORT') }}</template>
          </span>
          <woot-button
            v-if="row.case_ticket"
            size="tiny"
            variant="clear"
            color-scheme="secondary"
            icon="open"
            :title="t('OPEN_CASE')"
            @click="openCase(row)"
          />
        </li>
      </ul>
    </template>

    <!-- Lo que le toca al cliente (en su portal) -->
    <template v-else-if="view === 'client'">
      <ul
        class="p-0 m-0 list-none bg-white border divide-y rounded-lg dark:bg-slate-900 border-slate-75 dark:border-slate-700 divide-slate-50 dark:divide-slate-800"
      >
        <li
          v-for="row in clientTasks"
          :key="`c-${row.id}`"
          class="flex flex-wrap items-center gap-x-3 gap-y-1 px-3 py-2"
        >
          <span class="flex flex-col flex-1 min-w-[12rem]">
            <span
              class="text-sm font-medium text-slate-800 dark:text-slate-100"
            >
              {{ row.title }}
            </span>
            <span class="text-xs text-slate-500 dark:text-slate-400">
              {{ caseLabel(row) }}
              <template v-if="clientOf(row)"> · {{ clientOf(row) }}</template>
            </span>
          </span>
          <span class="text-sm text-slate-600 dark:text-slate-300">
            {{ when(row) }}
          </span>
          <woot-button
            size="tiny"
            variant="smooth"
            :is-loading="busyId === row.id"
            @click="remind(row)"
          >
            {{ $t('CASE_TICKETS.TASKS.MY_DAY.CLIENT.REMIND') }}
          </woot-button>
          <woot-button
            v-if="row.case_ticket"
            size="tiny"
            variant="clear"
            color-scheme="secondary"
            icon="open"
            :title="t('OPEN_CASE')"
            @click="openCase(row)"
          />
        </li>
      </ul>
    </template>

    <!-- Las que se repiten (las series) -->
    <template v-else>
      <p
        v-if="!series.length"
        class="py-6 m-0 text-sm text-center text-slate-500 dark:text-slate-400"
      >
        {{ t('EMPTY.recurring') }}
      </p>
      <ul
        v-else
        class="p-0 m-0 list-none bg-white border divide-y rounded-lg dark:bg-slate-900 border-slate-75 dark:border-slate-700 divide-slate-50 dark:divide-slate-800"
      >
        <li
          v-for="rec in series"
          :key="`r-${rec.id}`"
          class="flex flex-wrap items-center gap-x-3 gap-y-1 px-3 py-2"
        >
          <fluent-icon
            icon="arrow-clockwise"
            size="16"
            class="text-slate-400"
          />
          <span class="flex flex-col flex-1 min-w-[12rem]">
            <span
              class="text-sm font-medium text-slate-800 dark:text-slate-100"
            >
              {{ rec.title }}
              <span
                v-if="rec.status === 'paused'"
                class="ml-1 px-1.5 py-0.5 text-xs rounded bg-amber-50 text-amber-700 dark:bg-amber-900/30 dark:text-amber-200"
              >
                {{ t('PAUSED') }}
              </span>
            </span>
            <span class="text-xs text-slate-500 dark:text-slate-400">
              {{ seriesLine(rec) }}
            </span>
          </span>
          <span
            v-if="seriesNext(rec)"
            class="text-sm text-slate-600 dark:text-slate-300"
          >
            {{ t('NEXT_ON', { date: seriesNext(rec) }) }}
          </span>
          <woot-button
            v-if="rec.case_ticket"
            size="tiny"
            variant="clear"
            color-scheme="secondary"
            icon="open"
            :title="t('OPEN_CASE')"
            @click="openCase(rec)"
          />
        </li>
      </ul>
    </template>

    <!-- Lo concluido: cerrado de entrada -->
    <section v-if="showHistory" class="pt-2">
      <button
        type="button"
        class="flex items-center gap-1 text-sm text-woot-600 dark:text-woot-300 hover:underline"
        data-test="pending-history-toggle"
        @click="historyOpen = !historyOpen"
      >
        <fluent-icon
          :icon="historyOpen ? 'chevron-down' : 'chevron-right'"
          size="14"
        />
        {{ t('SHOW_DONE') }}
      </button>
      <TaskReportsList v-if="historyOpen" class="mt-2" :filters="filters" />
    </section>

    <TaskHistoryModal
      v-if="historyTaskId"
      show
      :task-id="historyTaskId"
      @close="historyTaskId = null"
      @action="onHistoryAction"
    />
    <QuickTaskModal
      :show="showNew"
      :preset-contact="presetContact"
      :preset-organization="presetOrganization"
      :preset-repeat="newRepeat"
      @close="showNew = false"
    />
    <TaskReportModal
      :item="reportItem"
      @close="cancelReport"
      @reported="onReported"
    />
  </div>
</template>
