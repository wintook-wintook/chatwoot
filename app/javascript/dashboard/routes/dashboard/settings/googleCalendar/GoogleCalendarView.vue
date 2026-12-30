<script>
import { mapGetters } from 'vuex';
import Banner from 'dashboard/components/ui/Banner.vue';
import AlternateGoogleNotice from 'dashboard/components/alternates/AlternateGoogleNotice.vue'; // cuentas alternas
import CalendarView from '../../../../components/GoogleCalendar/CalendarView.vue';
import AgendaWidget from '../../../../components/GoogleCalendar/AgendaWidget.vue';
import CreateEventModal from '../../../../components/GoogleCalendar/CreateEventModal.vue';
import ShareAgendaModal from '../../../../components/GoogleCalendar/ShareAgendaModal.vue';
import ShareCalendarModal from '../../../../components/GoogleCalendar/ShareCalendarModal.vue';
import AgendaItemsAPI from '../../../../api/agendaItems';
import CaseMeetingsAPI from '../../../../api/caseMeetings';
import TaskReportModal from '../../../../views/gestorTickets/tasks/TaskReportModal.vue';
import taskReportFlow from '../../../../mixins/taskReportFlow';
import CancelItemModal from '../../../../components/cancel/CancelItemModal.vue';
import LinkifiedText from '../../../../components/GoogleCalendar/LinkifiedText.vue';
import { useAlert } from 'dashboard/composables';
import { format } from 'date-fns';
import { es } from 'date-fns/locale';

export default {
  name: 'GoogleCalendarView',
  components: {
    Banner,
    AlternateGoogleNotice,
    CalendarView,
    AgendaWidget,
    CreateEventModal,
    ShareAgendaModal,
    ShareCalendarModal,
    CancelItemModal,
    LinkifiedText,
    TaskReportModal,
  },
  // 2026-12-07 — «Concluir» desde la Agenda pide el reporte de cierre.
  mixins: [taskReportFlow],
  data() {
    return {
      showCreateModal: false,
      editingEvent: null,
      createStart: '',
      createEnd: '',
      createAllDay: false,
      showShareModal: false,
      pollInterval: null,
      currentRange: {},
      coworkerEvent: null,
      showShareCalendar: false,
      // fix/calendario_eliminar F2
      cancelTarget: null,
      cancelEvent: null,
      cancelBusy: false,
      cancelError: '',
      // feat/ventana_evento_calendario F5 — evento de un compañero
      cancelCoworkerRef: null,
      coworkerDeleteAsk: false,
      coworkerDeleteScope: 'one',
      coworkerDeleteNotify: true,
      coworkerDeleteBusy: false,
      coworkerDescExpanded: false,
      coworkerItemLoading: false,
    };
  },
  computed: {
    ...mapGetters({
      events: 'googleCalendar/getCalendarEvents',
      agendaItems: 'googleCalendar/getAgendaItems',
      calendars: 'googleCalendar/getCalendars',
      availability: 'googleCalendar/getCalendarAvailability',
      isConnected: 'googleCalendar/isCalendarConnected',
      eventsError: 'googleCalendar/getEventsError',
      googleEmail: 'googleCalendar/getCalendarEmail',
      uiFlags: 'googleCalendar/getCalendarUIFlags',
      agents: 'agents/getAgents',
      coworkers: 'googleCalendar/getCoworkers',
      coworkerEvents: 'googleCalendar/getCoworkerEvents',
      selectedCoworkerIds: 'googleCalendar/getSelectedCoworkerIds',
      coworkersError: 'googleCalendar/getCoworkersError',
    }),
    eventsErrorMessage() {
      const known = ['reconnect', 'scopes', 'limit', 'down', 'ours', 'partial'];
      const key = known.includes(this.eventsError) ? this.eventsError : 'other';
      return this.$t(`GOOGLE_CALENDAR.EVENTS_ERROR.${key.toUpperCase()}`);
    },
    canReconnect() {
      return !['limit', 'down', 'ours', 'partial'].includes(this.eventsError);
    },
    // Solo los palomeados y que siguen compartiendo, con su nombre para el calendario.
    coworkerEventRows() {
      const names = Object.fromEntries(
        this.agents.map(a => [a.id, a.available_name || a.name])
      );
      return this.coworkerEvents
        .filter(
          r =>
            this.selectedCoworkerIds.includes(r.agent_id) && names[r.agent_id]
        )
        .map(r => ({ ...r, name: names[r.agent_id] }));
    },
    // Ventanita de solo lectura (computed: en <template> no se puede usar ?. con webpack 4).
    // F5 (D7) — con su «Hacer cambios»: tarea agendada → cancelar; solo Google → eliminar.
    coworkerCanEdit() {
      return !!(this.coworkerEvent && this.coworkerEvent.canSchedule);
    },
    // 2026-12-07 — su tarea agendada: la cambio si soy responsable, tengo la Agenda en «Todo» o
    // me dio «Hacer cambios» (can_edit del servidor).
    coworkerCanEditItem() {
      return !!(
        this.coworkerEvent &&
        this.coworkerEvent.agendaItem &&
        this.coworkerEvent.canEditItem
      );
    },
    coworkerCanCancel() {
      return (
        (this.coworkerCanEdit || this.coworkerCanEditItem) &&
        !!this.coworkerEvent.agendaItem
      );
    },
    coworkerMeetingUrl() {
      return this.coworkerEvent ? this.coworkerEvent.meetingUrl || '' : '';
    },
    coworkerGuests() {
      return this.coworkerEvent
        ? (this.coworkerEvent.attendeeEmails || []).join(', ')
        : '';
    },
    coworkerDescriptionLong() {
      const text = this.coworkerEventDescription;
      return text.split('\n').length > 8 || text.length > 600;
    },
    // Quienes me dieron «Hacer cambios»: puedo mover sus tareas agendadas en el calendario.
    schedulableAgentIds() {
      return (this.coworkers || [])
        .filter(c => c.can_schedule)
        .map(c => c.agent_id);
    },
    coworkerCanDelete() {
      return this.coworkerCanEdit && !this.coworkerEvent.agendaItem;
    },
    coworkerEventHeader() {
      if (this.coworkerCanEditItem) {
        return this.$t('GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.CAN_EDIT_ITEM');
      }
      return this.$t(
        this.coworkerCanEdit
          ? 'GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.CAN_EDIT'
          : 'GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.READ_ONLY'
      );
    },
    coworkerEventTitle() {
      const name = this.coworkerEvent ? this.coworkerEvent.name : '';
      return this.$t('GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.TITLE', { name });
    },
    coworkerEventSummary() {
      if (!this.coworkerEvent) return '';
      return (
        this.coworkerEvent.summary || this.$t('GOOGLE_CALENDAR.COWORKERS.BUSY')
      );
    },
    eventLabels() {
      return {
        when: this.$t('GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.WHEN'),
        where: this.$t('GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.WHERE'),
        client: this.$t('GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.CLIENT'),
        description: this.$t(
          'GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.DESCRIPTION'
        ),
      };
    },
    coworkerEventDescription() {
      return this.coworkerEvent ? this.coworkerEvent.description || '' : '';
    },
    coworkerEventClient() {
      return this.coworkerEvent ? this.coworkerEvent.clientName || '' : '';
    },
    coworkerEventFromKontrolya() {
      return !!(this.coworkerEvent && this.coworkerEvent.fromKontrolya);
    },
    coworkerEventIsPrivate() {
      return !!(this.coworkerEvent && this.coworkerEvent.private);
    },
    coworkerEventLocation() {
      return this.coworkerEvent ? this.coworkerEvent.location || '' : '';
    },
    coworkerEventWhen() {
      const ev = this.coworkerEvent;
      if (!ev || !ev.start) return '';
      const day = format(ev.start, "EEEE d 'de' MMMM", { locale: es });
      if (ev.allDay)
        return `${day} · ${this.$t('GOOGLE_CALENDAR.EVENTS.ALL_DAY')}`;
      const end = ev.end ? ` – ${format(ev.end, 'HH:mm')}` : '';
      return `${day} · ${format(ev.start, 'HH:mm')}${end}`;
    },
  },
  mounted() {
    if (this.$route.query.oauth === 'success' && window.opener) {
      window.close();
      return;
    }
    this.$store.dispatch('agents/get');
    this.fetchData();
    this.$store.dispatch('googleCalendar/fetchCalendars');
    this.$store.dispatch('googleCalendar/fetchCoworkers');
    // El estado de los compañeros (compartido / ocupado ahora) va con el sondeo, no con la semana.
    this.pollInterval = setInterval(() => {
      this.fetchData(this.currentRange);
      this.$store.dispatch('googleCalendar/fetchCoworkers');
    }, 30000);
  },
  beforeDestroy() {
    clearInterval(this.pollInterval);
  },
  methods: {
    fetchData(range = {}) {
      if (range.start) this.currentRange = range;
      this.$store.dispatch('googleCalendar/fetchEvents', this.currentRange);
      this.$store.dispatch(
        'googleCalendar/fetchAgendaItems',
        this.currentRange
      );
      this.$store.dispatch(
        'googleCalendar/fetchAvailability',
        this.currentRange
      );
      this.$store.dispatch(
        'googleCalendar/fetchCoworkerEvents',
        this.currentRange
      );
    },
    toggleCoworker(agentId) {
      this.$store.dispatch('googleCalendar/toggleCoworker', { agentId });
    },
    onCoworkerEventClicked(payload) {
      this.coworkerEvent = payload;
    },
    closeCoworkerEvent() {
      this.coworkerEvent = null;
      this.coworkerDescExpanded = false;
      this.coworkerDeleteAsk = false;
      this.coworkerDeleteScope = 'one';
      this.coworkerDeleteNotify = true;
    },
    // 2026-12-07 — editar la tarea agendada del compañero en la ventana de siempre (la trae
    // completa: cliente, participantes, invitados y si la puedo cambiar).
    async editCoworkerItem() {
      const ev = this.coworkerEvent;
      this.coworkerItemLoading = true;
      try {
        const { data } = await AgendaItemsAPI.show(ev.agendaItem.id);
        const item = data.agenda_item;
        this.closeCoworkerEvent();
        this.editingEvent = {
          id: `agenda-${item.id}`,
          title: item.title,
          startStr: item.start,
          endStr: item.end,
          allDay: false,
          extendedProps: {
            calendarId: item.google_calendar_id || 'primary',
            description: item.description || '',
            location: item.location || '',
            attendees: [],
            agendaItem: item,
          },
        };
        this.showCreateModal = true;
      } catch (e) {
        useAlert(
          e?.response?.data?.error ||
            this.$t('GOOGLE_CALENDAR.EDIT_EVENT.LOAD_ERROR')
        );
      } finally {
        this.coworkerItemLoading = false;
      }
    },
    // F5 — cancelar la tarea agendada del compañero (sin «reprogramar»: no se edita aquí).
    cancelCoworkerItem() {
      const ev = this.coworkerEvent;
      this.closeCoworkerEvent();
      this.cancelEvent = null;
      this.cancelError = '';
      this.cancelCoworkerRef = { agentId: ev.agentId, eventId: ev.eventId };
      this.cancelTarget = { ...ev.agendaItem };
    },
    async deleteCoworkerEvent() {
      const ev = this.coworkerEvent;
      this.coworkerDeleteBusy = true;
      try {
        await this.$store.dispatch('googleCalendar/deleteCoworkerEvent', {
          agentId: ev.agentId,
          eventId: ev.eventId,
          scope: ev.recurringEventId ? this.coworkerDeleteScope : 'one',
          notify: ev.guests > 0 && this.coworkerDeleteNotify,
          seriesId: ev.recurringEventId,
        });
        useAlert(this.$t('GOOGLE_CALENDAR.DELETE_EVENT.DELETE_DONE'));
        this.closeCoworkerEvent();
      } catch (e) {
        useAlert(
          e?.response?.data?.error ||
            this.$t('GOOGLE_CALENDAR.DELETE_EVENT.ERROR')
        );
      } finally {
        this.coworkerDeleteBusy = false;
      }
    },
    connectAccount() {
      this.$store.dispatch('googleCalendar/connectAccount');
    },
    toggleCalendar(calendarId) {
      this.$store.dispatch('googleCalendar/toggleCalendar', calendarId);
    },
    openCreate() {
      this.editingEvent = null;
      this.createStart = '';
      this.createEnd = '';
      this.createAllDay = false;
      this.showCreateModal = true;
    },
    onEventClicked(fcEvent) {
      this.editingEvent = fcEvent;
      this.showCreateModal = true;
    },
    onDateSelected({ start, end, allDay }) {
      this.editingEvent = null;
      this.createStart = start;
      this.createEnd = end;
      this.createAllDay = allDay;
      this.showCreateModal = true;
    },
    onModalClose() {
      this.showCreateModal = false;
      this.editingEvent = null;
    },
    // fix/calendario_eliminar F2 — la ventana del evento se cierra y abre «Cancelar con motivo»
    // (no una ventana encima de otra). «Reprogramar» la vuelve a abrir para cambiar la hora.
    openCancelItem(item) {
      this.cancelCoworkerRef = null;
      this.cancelEvent = this.editingEvent;
      this.onModalClose();
      this.cancelError = '';
      this.cancelTarget = {
        ...item,
        has_client: !!(item.contact || item.organization || item.case_ticket),
      };
    },
    // 2026-12-07 — Concluir desde la Agenda: se cierra la ventana del evento, se pide el reporte
    // de cierre (¿se realizó o no asistió?) y se concluye. Con caso va por el caso (queda en su
    // actividad); sin caso, por la Agenda. Igual que «Mi día».
    concludeItem(item) {
      this.onModalClose();
      const { id, title } = item;
      this.askReport({ type: 'meeting', id, title, askAttendance: true }, r =>
        this.holdItem(item, r.status || 'held')
      );
    },
    async holdItem(item, status) {
      try {
        if (item.case_ticket) {
          await CaseMeetingsAPI.hold(item.case_ticket.id, item.id, status);
        } else {
          await AgendaItemsAPI.updateItem(item.id, { status });
        }
        useAlert(
          this.$t(
            status === 'no_show'
              ? 'GOOGLE_CALENDAR.EDIT_EVENT.CONCLUDE_NO_SHOW_DONE'
              : 'GOOGLE_CALENDAR.EDIT_EVENT.CONCLUDE_DONE'
          )
        );
        return true;
      } catch (e) {
        // El reporte ya quedó guardado: se dice claro y al reintentar no se vuelve a pedir.
        const reason = [].concat(e?.response?.data?.error || []).join(', ');
        useAlert(
          this.$t('GOOGLE_CALENDAR.EDIT_EVENT.CONCLUDE_FAILED', {
            reason:
              reason ||
              this.$t('GOOGLE_CALENDAR.EDIT_EVENT.CONCLUDE_FAILED_REASON'),
          })
        );
        return false;
      } finally {
        this.fetchData();
      }
    },
    rescheduleInstead() {
      this.cancelTarget = null;
      this.editingEvent = this.cancelEvent;
      this.showCreateModal = !!this.cancelEvent;
    },
    async submitCancel(reason) {
      this.cancelBusy = true;
      this.cancelError = '';
      try {
        const { data } = await AgendaItemsAPI.updateItem(this.cancelTarget.id, {
          ...reason,
          status: 'cancelled',
        });
        let notice = 'GOOGLE_CALENDAR.EDIT_EVENT.CANCEL_ITEM_DONE';
        if (data.client_notice) {
          notice = data.client_notice.sent
            ? 'CANCEL_ITEM.NOTICE_SENT'
            : 'CANCEL_ITEM.NOTICE_FAILED';
        }
        useAlert(this.$t(notice));
        if (this.cancelCoworkerRef) {
          this.$store.dispatch(
            'googleCalendar/removeCoworkerEvent',
            this.cancelCoworkerRef
          );
          this.cancelCoworkerRef = null;
        }
        this.cancelTarget = null;
        this.cancelEvent = null;
        this.fetchData();
      } catch (e) {
        this.cancelError = e.response?.data?.error || '';
      } finally {
        this.cancelBusy = false;
      }
    },
    async onEventDropped({
      eventId,
      start_time,
      end_time,
      calendar_id,
      agendaItem,
      revert,
    }) {
      try {
        // Con tarea agendada se mueve ella: lleva el cambio a Google.
        if (agendaItem) {
          await AgendaItemsAPI.updateItem(agendaItem.id, {
            starts_at: start_time,
            ends_at: end_time,
          });
          this.fetchData();
          return;
        }
        await this.$store.dispatch('googleCalendar/updateEvent', {
          eventId,
          start_time,
          end_time,
          calendar_id,
        });
      } catch {
        revert();
      }
    },
    async disconnect() {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.$t('GOOGLE_CALENDAR.DISCONNECT.CONFIRM')))
        return;
      await this.$store.dispatch('googleCalendar/disconnectAccount');
    },
  },
};
</script>

<template>
  <div class="flex flex-1 h-full overflow-hidden">
    <!-- Plan-Agenda — sin Google también se agenda; conectarlo es opcional. -->
    <div class="flex flex-col flex-1 overflow-hidden">
      <AlternateGoogleNotice />
      <!-- GO0 — por qué no se ven los eventos de Google -->
      <Banner
        v-if="eventsError"
        color-scheme="alert"
        :banner-message="eventsErrorMessage"
        :has-action-button="canReconnect"
        :action-button-label="$t('GOOGLE_CALENDAR.RECONNECT.BUTTON')"
        action-button-icon="arrow-clockwise"
        @click="connectAccount"
      />
      <!-- Top bar -->
      <div
        class="flex items-center justify-between px-4 py-2 border-b border-slate-100 dark:border-slate-700"
      >
        <span class="text-xs text-slate-500 dark:text-slate-400">
          <template v-if="isConnected">
            {{ $t('GOOGLE_CALENDAR.CONNECTED_AS') }}
            <strong>{{ googleEmail }}</strong>
            · {{ $t('GOOGLE_CALENDAR.AGENDA_LINK.LEGEND_NO_TASK') }}
          </template>
          <template v-else>
            {{ $t('GOOGLE_CALENDAR.AGENDA_LINK.NOT_CONNECTED') }}
          </template>
        </span>
        <div class="flex gap-2">
          <woot-button size="small" @click="openCreate">
            <fluent-icon icon="add" size="14" class="mr-1" />
            {{ $t('GOOGLE_CALENDAR.EVENTS.NEW_EVENT') }}
          </woot-button>
          <woot-button
            v-if="!isConnected"
            size="small"
            variant="smooth"
            icon="brand-google"
            :is-loading="uiFlags.isConnecting"
            @click="connectAccount"
          >
            {{ $t('GOOGLE_CALENDAR.CONNECT.BUTTON') }}
          </woot-button>
          <!-- fix/calendario_google F3c — qué ve cada compañero de mi agenda -->
          <woot-button
            v-if="isConnected"
            size="small"
            variant="smooth"
            @click="showShareCalendar = true"
          >
            <fluent-icon icon="people" size="14" class="mr-1" />
            {{ $t('GOOGLE_CALENDAR.SHARE_CALENDAR.BUTTON') }}
          </woot-button>
          <woot-button
            v-if="isConnected"
            size="small"
            variant="smooth"
            @click="showShareModal = true"
          >
            <fluent-icon icon="send" size="14" class="mr-1" />
            {{ $t('GOOGLE_CALENDAR.SHARE_AGENDA.TITLE') }}
          </woot-button>
          <woot-button
            v-if="isConnected"
            size="small"
            variant="smooth"
            :is-loading="uiFlags.isConnecting"
            @click="connectAccount"
          >
            <fluent-icon icon="arrow-clockwise" size="14" class="mr-1" />
            {{ $t('GOOGLE_CALENDAR.RECONNECT.BUTTON') }}
          </woot-button>
          <woot-button
            v-if="isConnected"
            size="small"
            variant="smooth"
            color-scheme="alert"
            @click="disconnect"
          >
            {{ $t('GOOGLE_CALENDAR.DISCONNECT.BUTTON') }}
          </woot-button>
        </div>
      </div>

      <div class="flex flex-1 overflow-hidden">
        <CalendarView
          :events="events"
          :agenda-items="agendaItems"
          :availability="availability"
          :calendars="calendars"
          :coworker-events="coworkerEventRows"
          :schedulable-agent-ids="schedulableAgentIds"
          class="flex-1"
          @rangeChanged="fetchData"
          @eventDropped="onEventDropped"
          @eventClicked="onEventClicked"
          @dateSelected="onDateSelected"
          @coworkerEventClicked="onCoworkerEventClicked"
        />
        <AgendaWidget
          :events="events"
          :calendars="calendars"
          :agents="agents"
          :coworkers="coworkers"
          :selected-coworker-ids="selectedCoworkerIds"
          :coworkers-error="coworkersError"
          :coworker-events="coworkerEvents"
          :google-email="googleEmail || ''"
          @toggleCalendar="toggleCalendar"
          @toggleCoworker="toggleCoworker"
          @openShareCalendar="showShareCalendar = true"
        />
      </div>
    </div>

    <CreateEventModal
      :show="showCreateModal"
      :edit-event="editingEvent"
      :initial-start="createStart"
      :initial-end="createEnd"
      :initial-all-day="createAllDay"
      @close="onModalClose"
      @created="fetchData"
      @cancelItem="openCancelItem"
      @concludeItem="concludeItem"
    />

    <!-- 2026-12-07 — reporte de cierre al concluir (siempre encima de todo) -->
    <TaskReportModal
      :item="reportItem"
      @close="cancelReport"
      @reported="onReported"
    />

    <!-- fix/calendario_eliminar F2 — cancelar la tarea agendada con motivo (la de Tickets) -->
    <CancelItemModal
      :show="!!cancelTarget"
      :item="cancelTarget"
      kind="meeting"
      :busy="cancelBusy"
      :error="cancelError"
      :allow-reschedule="!cancelCoworkerRef"
      @close="cancelTarget = null"
      @reschedule="rescheduleInstead"
      @submit="submitCancel"
    />

    <ShareAgendaModal :show="showShareModal" @close="showShareModal = false" />

    <!-- fix/calendario_google F3c — con quién comparto mi calendario -->
    <ShareCalendarModal
      :show="showShareCalendar"
      @close="showShareCalendar = false"
    />

    <!-- fix/calendario_google — evento de un compañero: solo lectura -->
    <woot-modal
      :show="!!coworkerEvent"
      :on-close="closeCoworkerEvent"
      size="small"
    >
      <woot-modal-header
        :header-title="coworkerEventTitle"
        :header-content="coworkerEventHeader"
      />
      <div class="px-8 pb-8 pt-2 space-y-3">
        <p class="text-sm font-medium text-slate-800 dark:text-slate-100">
          {{ coworkerEventSummary }}
        </p>
        <p
          v-if="coworkerEventIsPrivate"
          class="text-xs text-slate-500 dark:text-slate-400"
        >
          {{ $t('GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.PRIVATE') }}
        </p>
        <div class="text-sm text-slate-600 dark:text-slate-300">
          <span class="font-medium">{{ eventLabels.when }}:</span>
          {{ coworkerEventWhen }}
        </div>
        <div
          v-if="coworkerEventLocation"
          class="text-sm text-slate-600 dark:text-slate-300"
        >
          <span class="font-medium">{{ eventLabels.where }}:</span>
          {{ coworkerEventLocation }}
        </div>
        <!-- 2026-12-02 — cliente y descripción (con ligas), si los comparte o es de Kontrolya -->
        <div
          v-if="coworkerEventClient"
          class="text-sm text-slate-600 dark:text-slate-300"
        >
          <span class="font-medium">{{ eventLabels.client }}:</span>
          {{ coworkerEventClient }}
        </div>
        <div
          v-if="coworkerEventDescription"
          class="text-sm text-slate-600 dark:text-slate-300"
          data-test="coworker-description"
        >
          <span class="block font-medium">{{ eventLabels.description }}:</span>
          <LinkifiedText
            :text="coworkerEventDescription"
            class="overflow-y-auto"
            :class="{ 'max-h-48': !coworkerDescExpanded }"
          />
          <button
            v-if="coworkerDescriptionLong"
            type="button"
            class="p-0 mt-1 text-xs text-woot-600 hover:underline"
            @click="coworkerDescExpanded = !coworkerDescExpanded"
          >
            {{
              coworkerDescExpanded
                ? $t('GOOGLE_CALENDAR.EDIT_EVENT.SHOW_LESS_DESCRIPTION')
                : $t('GOOGLE_CALENDAR.EDIT_EVENT.SHOW_FULL_DESCRIPTION')
            }}
          </button>
        </div>
        <!-- 2026-12-07 — liga de la reunión e invitados (p. ej. de Calendly) -->
        <div
          v-if="coworkerMeetingUrl"
          class="text-sm text-slate-600 dark:text-slate-300 truncate"
        >
          <span class="font-medium">
            {{ $t('GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.MEETING_URL') }}:
          </span>
          <a
            :href="coworkerMeetingUrl"
            target="_blank"
            rel="noopener noreferrer"
            class="text-woot-600 hover:underline"
          >
            {{ coworkerMeetingUrl }}
          </a>
        </div>
        <div
          v-if="coworkerGuests"
          class="text-sm text-slate-600 dark:text-slate-300"
        >
          <span class="font-medium">
            {{ $t('GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.GUESTS') }}:
          </span>
          {{ coworkerGuests }}
        </div>
        <p
          v-if="coworkerEventFromKontrolya"
          class="text-xs text-slate-500 dark:text-slate-400"
        >
          {{ $t('GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.FROM_KONTROLYA') }}
        </p>
        <!-- feat/ventana_evento_calendario F5 (D7) — con su «Hacer cambios» -->
        <div
          v-if="coworkerDeleteAsk"
          class="flex flex-col gap-2 p-2 text-sm border rounded-md border-red-200 dark:border-red-800"
          data-test="coworker-delete-ask"
        >
          <p class="m-0 font-medium text-slate-800 dark:text-slate-100">
            {{
              $t('GOOGLE_CALENDAR.DELETE_EVENT.DELETE_TITLE', {
                title: coworkerEventSummary,
              })
            }}
          </p>
          <p class="m-0 text-slate-600 dark:text-slate-300">
            {{
              $t('GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.DELETE_DESC', {
                name: coworkerEvent.name,
              })
            }}
          </p>
          <div v-if="coworkerEvent.recurringEventId" class="flex gap-4">
            <label class="flex items-center gap-2">
              <input
                v-model="coworkerDeleteScope"
                type="radio"
                value="one"
                class="!m-0"
              />
              {{ $t('GOOGLE_CALENDAR.DELETE_EVENT.ONLY_THIS') }}
            </label>
            <label class="flex items-center gap-2">
              <input
                v-model="coworkerDeleteScope"
                type="radio"
                value="all"
                class="!m-0"
              />
              {{ $t('GOOGLE_CALENDAR.DELETE_EVENT.ALL_SERIES') }}
            </label>
          </div>
          <label
            v-if="coworkerEvent.guests > 0"
            class="flex items-center gap-2"
          >
            <input
              v-model="coworkerDeleteNotify"
              type="checkbox"
              class="!m-0"
            />
            {{
              $t('GOOGLE_CALENDAR.DELETE_EVENT.NOTIFY', {
                count: coworkerEvent.guests,
              })
            }}
          </label>
          <div class="flex justify-end gap-2">
            <woot-button variant="clear" @click="coworkerDeleteAsk = false">
              {{ $t('GOOGLE_CALENDAR.DELETE_EVENT.BACK') }}
            </woot-button>
            <woot-button
              color-scheme="alert"
              :is-loading="coworkerDeleteBusy"
              data-test="coworker-delete-confirm"
              @click="deleteCoworkerEvent"
            >
              {{ $t('GOOGLE_CALENDAR.DELETE_EVENT.DELETE_CONFIRM') }}
            </woot-button>
          </div>
        </div>
        <div class="flex justify-end gap-2">
          <div v-if="!coworkerDeleteAsk" class="flex gap-2 mr-auto">
            <woot-button
              v-if="coworkerCanEditItem"
              variant="smooth"
              :is-loading="coworkerItemLoading"
              data-test="coworker-edit-item"
              @click="editCoworkerItem"
            >
              {{ $t('GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.EDIT') }}
            </woot-button>
            <woot-button
              v-if="coworkerCanCancel"
              variant="clear"
              color-scheme="alert"
              data-test="coworker-cancel-item"
              @click="cancelCoworkerItem"
            >
              {{ $t('GOOGLE_CALENDAR.EDIT_EVENT.CANCEL_ITEM') }}
            </woot-button>
            <woot-button
              v-if="coworkerCanDelete"
              variant="clear"
              color-scheme="alert"
              data-test="coworker-delete"
              @click="coworkerDeleteAsk = true"
            >
              {{ $t('GOOGLE_CALENDAR.DELETE_EVENT.DELETE') }}
            </woot-button>
          </div>
          <woot-button variant="clear" @click="closeCoworkerEvent">
            {{ $t('GOOGLE_CALENDAR.COWORKERS.EVENT_MODAL.CLOSE') }}
          </woot-button>
        </div>
      </div>
    </woot-modal>
  </div>
</template>
