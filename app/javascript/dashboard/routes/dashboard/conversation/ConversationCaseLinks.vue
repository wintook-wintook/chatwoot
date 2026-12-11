<!--
  Panel de la conversación — los casos a los que está ligada (GET conversations/:id/case_links) con
  «Mover a otro caso» (MoveConversationModal) y «Desligar del caso» (DELETE case_tickets/:id/conversations/:display_id).
  Si era la principal, sube la adicional más antigua del caso; si no hay, el caso se queda sin conversación principal
  (lo avisa). Un caso cerrado solo se enseña. Sin casos ligados no ocupa lugar.
-->
<script>
import { useAlert } from 'dashboard/composables';
import CaseTicketsAPI from 'dashboard/api/caseTickets';
import ConversationCaseLinksAPI from 'dashboard/api/conversationCaseLinks';
import { frontendURL } from 'dashboard/helper/URLHelper';
import MoveConversationModal from 'dashboard/views/gestorTickets/activity/MoveConversationModal.vue';

const T = 'CONVERSATION.CASE_LINKS';

export default {
  name: 'ConversationCaseLinks',
  components: { MoveConversationModal },
  props: {
    conversationId: { type: [Number, String], required: true },
  },
  data() {
    return { cases: [], moving: null, busyId: null };
  },
  watch: {
    conversationId: { immediate: true, handler: 'load' },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async load() {
      try {
        const { data } = await ConversationCaseLinksAPI.get(
          this.conversationId
        );
        this.cases = data.cases || [];
      } catch (_e) {
        this.cases = [];
      }
    },
    caseUrl(ticket) {
      const accountId = this.$route.params.accountId;
      return frontendURL(`accounts/${accountId}/tickets/${ticket.id}`);
    },
    conversationFor(ticket) {
      return { display_id: this.conversationId, primary: ticket.primary };
    },
    onMoved() {
      this.moving = null;
      this.load();
    },
    async unlink(ticket) {
      const key = ticket.primary ? 'UNLINK_PRIMARY_CONFIRM' : 'UNLINK_CONFIRM';
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t(key, { folio: ticket.folio }))) return;
      this.busyId = ticket.id;
      try {
        const { data } = await CaseTicketsAPI.unlinkConversation(
          ticket.id,
          this.conversationId
        );
        const promoted = data && data.promoted_display_id;
        let message = this.t('UNLINKED', { folio: ticket.folio });
        if (ticket.primary)
          message = promoted
            ? this.t('UNLINKED_PROMOTED', { folio: ticket.folio, id: promoted })
            : this.t('UNLINKED_NO_PRIMARY', { folio: ticket.folio });
        useAlert(message);
        this.load();
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('ERROR'));
      } finally {
        this.busyId = null;
      }
    },
  },
};
</script>

<template>
  <div :class="{ 'mb-3': cases.length }" data-test="conversation-case-links">
    <template v-if="cases.length">
      <span
        class="block mb-1 text-sm font-medium text-slate-800 dark:text-slate-100"
      >
        {{ t('TITLE') }}
      </span>
      <div
        v-for="ticket in cases"
        :key="ticket.id"
        class="flex flex-col gap-1 p-2 mb-1 text-sm border rounded-md border-slate-100 dark:border-slate-700"
      >
        <router-link
          :to="caseUrl(ticket)"
          class="truncate text-woot-600 hover:underline"
        >
          {{ ticket.folio }}
          <template v-if="ticket.title"> · {{ ticket.title }}</template>
        </router-link>
        <span class="text-xs text-slate-500">
          {{ ticket.primary ? t('PRIMARY') : t('EXTRA') }}
        </span>
        <div v-if="ticket.editable" class="flex flex-wrap gap-2">
          <button
            type="button"
            class="inline-flex items-center gap-1 px-2 py-0.5 text-xs border rounded-md text-slate-700 border-slate-200 hover:bg-slate-50 dark:text-slate-200 dark:border-slate-600 dark:hover:bg-slate-800"
            :disabled="busyId === ticket.id"
            @click="moving = ticket"
          >
            <fluent-icon icon="arrow-swap" size="12" />
            {{ t('MOVE') }}
          </button>
          <button
            type="button"
            class="inline-flex items-center gap-1 px-2 py-0.5 text-xs text-red-700 border border-red-200 rounded-md hover:bg-red-50 dark:text-red-400 dark:border-red-800 dark:hover:bg-red-900/30"
            :disabled="busyId === ticket.id"
            @click="unlink(ticket)"
          >
            <fluent-icon icon="dismiss" size="12" />
            {{ t('UNLINK') }}
          </button>
        </div>
        <span v-else class="text-xs text-slate-500">{{ t('CLOSED') }}</span>
      </div>
      <MoveConversationModal
        v-if="moving"
        :ticket="moving"
        :conversation="conversationFor(moving)"
        @close="moving = null"
        @moved="onMoved"
      />
    </template>
  </div>
</template>
