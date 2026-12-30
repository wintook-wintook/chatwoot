<script>
import { mapGetters } from 'vuex';
import TableFooter from 'dashboard/components/widgets/TableFooter.vue';

import NotificationTable from './NotificationTable.vue';

import { ACCOUNT_EVENTS } from '../../../../helper/AnalyticsHelper/events';
export default {
  components: {
    NotificationTable,
    TableFooter,
  },
  computed: {
    ...mapGetters({
      accountId: 'getCurrentAccountId',
      meta: 'notifications/getMeta',
      records: 'notifications/getNotifications',
      uiFlags: 'notifications/getUIFlags',
    }),
  },
  mounted() {
    this.$store.dispatch('notifications/get', { page: 1 });
  },
  methods: {
    onPageChange(page) {
      // Conserva lo demás de la dirección (p. ej. ?tab=notifications en Mi resumen).
      const query = new URLSearchParams(window.location.search);
      query.set('page', page);
      window.history.pushState({}, null, `${this.$route.path}?${query}`);
      this.$store.dispatch('notifications/get', { page });
    },
    openConversation(notification) {
      const {
        primary_actor_id: primaryActorId,
        primary_actor_type: primaryActorType,
        primary_actor: { id: conversationId },
        notification_type: notificationType,
      } = notification;

      this.$track(ACCOUNT_EVENTS.OPEN_CONVERSATION_VIA_NOTIFICATION, {
        notificationType,
      });
      this.$store.dispatch('notifications/read', {
        id: notification.id,
        primaryActorId,
        primaryActorType,
        unreadCount: this.meta.unreadCount,
      });

      // @tickets_cases Fase A — los tickets no tienen conversación: van a su detalle.
      // Agenda: participante de una tarea agendada → su «Mi día».
      // Ya se corrigió una falla que le pasó: su chat del Centro de ayuda.
      if (
        ['SupportFaultNotice', 'SupportInvestigation'].includes(
          primaryActorType
        )
      ) {
        const { url } = notification.meta || {};
        if (url) window.open(url, '_blank', 'noopener');
        return;
      }
      // Tareas que se repiten: «No se hizo…» → su pantalla.
      if (primaryActorType === 'TaskRecurrence') {
        this.$router.push(
          `/app/accounts/${this.accountId}/tickets/recurring-tasks`
        );
        return;
      }
      // Tablero de control: un indicador se puso en amarillo o rojo → su tablero con el detalle abierto.
      if (primaryActorType === 'BiIndicator') {
        const board = (notification.meta || {}).dashboard_id;
        this.$router.push(
          `/app/accounts/${this.accountId}/control-boards?board=${board}&indicator=${primaryActorId}`
        );
        return;
      }
      if (primaryActorType === 'CaseMeeting') {
        this.$router.push(
          `/app/accounts/${this.accountId}/tickets/tasks?tab=my_day`
        );
        return;
      }
      if (primaryActorType === 'CaseTicket') {
        this.$router.push(
          `/app/accounts/${this.accountId}/tickets/${primaryActorId}`
        );
        return;
      }

      this.$router.push(
        `/app/accounts/${this.accountId}/conversations/${conversationId}`
      );
    },
    onMarkAllDoneClick() {
      this.$track(ACCOUNT_EVENTS.MARK_AS_READ_NOTIFICATIONS);
      this.$store.dispatch('notifications/readAll');
    },
  },
};
</script>

<template>
  <div class="h-full overflow-y-auto">
    <div class="flex flex-col h-full">
      <NotificationTable
        :notifications="records"
        :is-loading="uiFlags.isFetching"
        :is-updating="uiFlags.isUpdating"
        :on-click-notification="openConversation"
        :on-mark-all-done-click="onMarkAllDoneClick"
      />
      <TableFooter
        class="border-t border-slate-75 dark:border-slate-700/50"
        :current-page="Number(meta.currentPage)"
        :total-count="meta.count"
        :page-size="15"
        @pageChange="onPageChange"
      />
    </div>
  </div>
</template>

<style lang="scss" scoped>
.notification--page {
  background: var(--white);
  overflow-y: auto;
  width: 100%;
}

.notification--content {
  display: flex;
  flex-direction: column;
  height: 100%;
}
</style>
