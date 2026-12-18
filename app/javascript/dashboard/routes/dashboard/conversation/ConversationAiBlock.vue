<!--
  «Agente IA» de la conversación (2026-12-18): un solo bloque arriba del panel con quién la atiende (agente listo,
  campaña, Seguimiento IA o Agente a medida), «La atiendo yo» y, dentro (slot), el botón «Delegar seguimiento» y los
  renglones de cada agente con Pausar / Reanudar / No escribirle. Reemplaza al campo «Agente IA» de las acciones.
-->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import ReadyAgentSessionsAPI from 'dashboard/api/readyAgentSessions';
import {
  getUserAccess,
  canWriteConversation,
} from 'dashboard/helper/accessHelper';

const T = 'CONVERSATION.AI_BLOCK';

export default {
  name: 'ConversationAiBlock',
  props: {
    conversationId: { type: [Number, String], default: null },
  },
  emits: ['taken', 'customTrackings'],
  data() {
    return { busy: false };
  },
  computed: {
    ...mapGetters({
      currentChat: 'getSelectedChat',
      currentUser: 'getCurrentUser',
      currentAccountId: 'getCurrentAccountId',
    }),
    agent() {
      return (this.currentChat && this.currentChat.ai_agent) || null;
    },
    name() {
      const agent = this.agent || {};
      const key = `CONVERSATION.AI_AGENT_FUNCTIONS.${agent.function}`;
      const fn = this.$te(key) ? this.$t(key) : '';
      return [fn, agent.name !== fn ? agent.name : '']
        .filter(Boolean)
        .join(' · ');
    },
    custom() {
      return !!this.agent && this.agent.function === 'custom';
    },
    readOnly() {
      const access = getUserAccess(this.currentUser, this.currentAccountId);
      return !canWriteConversation(access, this.currentChat);
    },
    mine() {
      const assignee = this.currentChat?.meta?.assignee;
      return !!assignee && assignee.id === this.currentUser.id;
    },
    canTake() {
      return !!this.agent && !this.readOnly && !this.mine;
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async take() {
      this.busy = true;
      try {
        await ReadyAgentSessionsAPI.take(this.conversationId);
        this.$store.dispatch('setCurrentChatAssignee', this.currentUser);
        useAlert(this.t('TAKEN'));
        this.$emit('taken');
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('TAKE_FAILED'));
      } finally {
        this.busy = false;
      }
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col gap-1.5 p-2 border rounded-lg border-slate-100 dark:border-slate-700"
    data-test="conversation-ai-block"
  >
    <div class="flex flex-wrap items-center gap-x-2 gap-y-1 text-xs">
      <fluent-icon icon="bot" size="14" class="flex-shrink-0 text-woot-600" />
      <span class="font-medium text-slate-700 dark:text-slate-200">
        {{ t('TITLE') }}
      </span>
      <span
        class="basis-full text-slate-600 dark:text-slate-300 order-last"
        data-test="ai-block-who"
      >
        {{ agent ? name : t('NONE') }}
      </span>
      <button
        v-if="custom"
        type="button"
        class="text-woot-600 hover:underline"
        @click="$emit('customTrackings')"
      >
        {{ t('CUSTOM_SEE') }}
      </button>
      <woot-button
        v-if="canTake"
        v-tooltip.top="t('TAKE_HINT')"
        size="tiny"
        variant="smooth"
        class="ltr:ml-auto rtl:mr-auto"
        :is-loading="busy"
        data-test="ai-take"
        @click="take"
      >
        {{ t('TAKE') }}
      </woot-button>
    </div>
    <slot />
  </div>
</template>
