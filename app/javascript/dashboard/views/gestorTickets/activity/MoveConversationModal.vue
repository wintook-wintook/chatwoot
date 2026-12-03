<!--
  Conversaciones del caso — «Mover a otro caso…». Lista los casos del mismo contacto
  que no están cerrados (GET …/conversations/move_targets) y mueve el vínculo en una
  sola petición (POST …/conversations/:display_id/move). La regla de siempre la cuida
  el servidor: una conversación no es principal de dos casos abiertos de la misma clase.
-->
<script>
import { useAlert } from 'dashboard/composables';
import CaseTicketsAPI from 'dashboard/api/caseTickets';

const T = 'CASE_TICKETS.ACTIVITY.MOVE_MODAL';

export default {
  name: 'MoveConversationModal',
  props: {
    ticket: { type: Object, required: true },
    // { display_id, primary, inbox_name }
    conversation: { type: Object, required: true },
  },
  emits: ['close', 'moved'],
  data() {
    return { cases: [], query: '', isLoading: false, savingId: null };
  },
  computed: {
    filtered() {
      const q = this.query.trim().toLowerCase();
      if (!q) return this.cases;
      return this.cases.filter(c =>
        `${c.folio || ''} ${c.title || ''}`.toLowerCase().includes(q)
      );
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async load() {
      this.isLoading = true;
      try {
        const { data } = await CaseTicketsAPI.getConversationMoveTargets(
          this.ticket.id
        );
        this.cases = data.cases || [];
      } catch (_e) {
        this.cases = [];
      } finally {
        this.isLoading = false;
      }
    },
    async move(target) {
      if (this.savingId) return;
      this.savingId = target.id;
      try {
        const { data } = await CaseTicketsAPI.moveConversation(
          this.ticket.id,
          this.conversation.display_id,
          target.id
        );
        useAlert(
          this.$t('CASE_TICKETS.ACTIVITY.MOVED', {
            id: this.conversation.display_id,
            folio: data.target_folio,
          })
        );
        this.$emit('moved', data);
      } catch (e) {
        useAlert(
          e.response?.data?.error || this.$t('CASE_TICKETS.ACTIVITY.ERROR')
        );
      } finally {
        this.savingId = null;
      }
    },
  },
};
</script>

<template>
  <woot-modal show :on-close="() => $emit('close')" size="medium">
    <div class="flex flex-col h-auto overflow-auto">
      <woot-modal-header
        :header-title="t('TITLE', { id: conversation.display_id })"
        :header-content="t('SUBTITLE')"
      />
      <div class="flex flex-col gap-3 px-8 pb-8">
        <p
          v-if="conversation.primary"
          class="m-0 text-sm text-amber-700 dark:text-amber-300"
        >
          {{ t('PRIMARY_NOTE') }}
        </p>
        <input
          v-model="query"
          type="search"
          class="!mb-0"
          :placeholder="t('SEARCH')"
        />
        <p v-if="isLoading" class="m-0 text-sm text-slate-500">
          {{ t('LOADING') }}
        </p>
        <p
          v-else-if="!filtered.length"
          class="m-0 text-sm text-slate-500 dark:text-slate-400"
        >
          {{ t('EMPTY') }}
        </p>
        <ul v-else class="flex flex-col gap-2 p-0 m-0 list-none">
          <li
            v-for="c in filtered"
            :key="c.id"
            class="flex items-center gap-3 p-3 border rounded-lg border-slate-200 dark:border-slate-700"
          >
            <div class="flex flex-col flex-1 min-w-0">
              <span
                class="text-sm font-medium truncate text-slate-800 dark:text-slate-100"
              >
                {{ c.folio }} · {{ c.title }}
              </span>
              <span class="text-xs text-slate-500 dark:text-slate-400">
                {{
                  [
                    c.case_type_name,
                    t(c.has_primary ? 'HAS_PRIMARY' : 'NO_PRIMARY'),
                  ]
                    .filter(Boolean)
                    .join(' · ')
                }}
              </span>
            </div>
            <woot-button
              size="small"
              :is-loading="savingId === c.id"
              :is-disabled="!!savingId"
              @click="move(c)"
            >
              {{ t('MOVE') }}
            </woot-button>
          </li>
        </ul>
        <div class="flex justify-end">
          <woot-button variant="clear" @click="$emit('close')">
            {{ t('CANCEL') }}
          </woot-button>
        </div>
      </div>
    </div>
  </woot-modal>
</template>
