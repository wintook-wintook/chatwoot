<!--
  «Agente IA» de la conversación (Plan-Agente-IA-en-Conversaciones, fase 2): quién la atiende (currentChat.ai_agent,
  Conversations::AiAttendant) y un selector para cambiarlo:
    · «Sin agente»: pausa el agente listo (ReadyAgentSessions, también el Vendedor de campaña) y el Seguimiento IA de
      esta conversación (AiFollowUps). Se reanudan desde su renglón arriba, junto al botón de Seguimiento IA. Los de
      «Agentes a medida» no se tocan aquí: se pausan desde sus seguimientos.
    · «Pasar a Seguimiento IA»: abre «Delegar a agente» (lo abre ContactPanel; emite `delegate`).
  Emite `changed` después de pausar, para que el panel recargue sus renglones.
-->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import ReadyAgentSessionsAPI from 'dashboard/api/readyAgentSessions';
import AiFollowUpsAPI from 'dashboard/api/aiFollowUps';

const T = 'CONVERSATION.AI_AGENT_FIELD';
const FOLLOW_UP = 'follow_up';
const CUSTOM = 'custom';

export default {
  name: 'ConversationAiAgentField',
  props: {
    conversationId: { type: [Number, String], required: true },
    readOnly: { type: Boolean, default: false }, // el rol solo ve la conversación
  },
  emits: ['delegate', 'changed'],
  data() {
    return { busy: false, choice: '' };
  },
  computed: {
    ...mapGetters({ currentChat: 'getSelectedChat' }),
    agent() {
      return this.currentChat.ai_agent || null;
    },
    // La función (Atención a clientes…) y, si dice algo más, su nombre (la campaña, el agente).
    label() {
      const agent = this.agent || {};
      const key = `CONVERSATION.AI_AGENT_FUNCTIONS.${agent.function}`;
      return this.$te(key) ? this.$t(key) : agent.name;
    },
    detail() {
      const agent = this.agent || {};
      return agent.name && agent.name !== this.label ? agent.name : '';
    },
    canDelegate() {
      return !this.agent || this.agent.function !== FOLLOW_UP;
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    onChoose(event) {
      const value = event.target.value;
      this.choice = '';
      event.target.value = '';
      if (value === 'none') this.stop();
      if (value === 'delegate') this.$emit('delegate');
    },
    async stop() {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t('STOP_CONFIRM'))) return;
      this.busy = true;
      try {
        const paused = (await this.pauseFollowUp()) + (await this.pauseReady());
        if (paused) useAlert(this.t('STOPPED'));
        else
          useAlert(
            this.agent && this.agent.function === CUSTOM
              ? this.t('STOP_CUSTOM')
              : this.t('NOTHING_TO_STOP')
          );
        await this.$store.dispatch('getConversation', this.conversationId);
        this.$emit('changed');
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('STOP_ERROR'));
      } finally {
        this.busy = false;
      }
    },
    // El Seguimiento IA activo de la conversación → en pausa. Regresa cuántos pausó.
    async pauseFollowUp() {
      const { data } = await AiFollowUpsAPI.forConversation(
        this.conversationId
      );
      const live = (data.payload || []).filter(f => f.status === 'active');
      await Promise.all(live.map(f => AiFollowUpsAPI.pause(f.id)));
      return live.length;
    },
    // El agente listo de la conversación (también el Vendedor de campaña) → en pausa.
    async pauseReady() {
      const { data } = await ReadyAgentSessionsAPI.forConversation(
        this.conversationId
      );
      const session = data.session;
      if (!session || session.status !== 'active') return 0;
      await ReadyAgentSessionsAPI.pause(session.id);
      return 1;
    },
  },
};
</script>

<template>
  <div class="mb-3" data-test="conversation-ai-agent">
    <span
      class="block mb-1 text-sm font-medium text-slate-800 dark:text-slate-100"
    >
      {{ t('TITLE') }}
    </span>
    <p
      v-if="agent"
      class="flex items-start gap-1.5 m-0 text-sm text-violet-700 dark:text-violet-300"
    >
      <fluent-icon icon="bot" size="14" class="mt-0.5 shrink-0" />
      <span>
        {{ label }}
        <span class="block text-xs text-slate-500 dark:text-slate-400">
          {{ t('ATTENDING') }}
          <template v-if="detail"> · {{ detail }}</template>
        </span>
      </span>
    </p>
    <p v-else class="m-0 text-sm text-slate-500 dark:text-slate-400">
      {{ t('NONE') }}
    </p>
    <select
      v-if="!readOnly"
      :value="choice"
      class="!mb-0 mt-1.5 h-8 text-sm"
      :disabled="busy"
      data-test="conversation-ai-agent-select"
      @change="onChoose"
    >
      <option value="">{{ busy ? t('WORKING') : t('CHANGE') }}</option>
      <option v-if="agent" value="none">{{ t('OPTION_NONE') }}</option>
      <option v-if="canDelegate" value="delegate">
        {{ t('OPTION_DELEGATE') }}
      </option>
    </select>
  </div>
</template>
