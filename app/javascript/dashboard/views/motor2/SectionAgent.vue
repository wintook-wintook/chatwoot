<script>
// Motor 2.0 › Agente: quién es, qué busca y por dónde atiende. El canal y los intentos son los
// mismos campos del 1.0 (FichaChannel, sin cambios): los usan las campañas y los intentos.
import formSection from './formSection';
import FichaChannel from '../contactTrackings/ficha/FichaChannel.vue';

export default {
  components: { FichaChannel },
  mixins: [formSection],
  props: {
    templateId: { type: Number, default: null },
    canAttend: { type: Boolean, default: true },
  },
  computed: {
    inboxes() {
      return this.options.inboxes || [];
    },
    // { id de la bandeja: nombre del otro agente que ya la atiende }
    takenBy() {
      const taken = {};
      (this.options.attended || [])
        .filter(agent => agent.id !== this.templateId)
        .forEach(agent => {
          agent.inbox_ids.forEach(id => {
            taken[id] = agent.name;
          });
        });
      return taken;
    },
  },
  methods: {
    // Al prenderlo sin bandejas elegidas, empieza con la de su canal.
    setAttending(on) {
      const { inboxId } = this.value.channel;
      const own = this.inboxes.some(i => i.id === inboxId);
      const useOwn =
        on &&
        !this.value.attendInboxIds.length &&
        own &&
        !this.takenBy[inboxId];
      this.$emit('input', {
        ...this.value,
        attending: on,
        attendInboxIds: useOwn ? [inboxId] : this.value.attendInboxIds,
      });
    },
    toggleInbox(id) {
      const ids = this.value.attendInboxIds;
      this.set(
        'attendInboxIds',
        ids.includes(id) ? ids.filter(i => i !== id) : [...ids, id]
      );
    },
  },
};
</script>

<template>
  <div class="space-y-4">
    <div class="grid gap-3 md:grid-cols-2">
      <label class="block">
        <span class="m2-label">{{ t('AGENT.NAME') }}</span>
        <input
          :value="value.name"
          type="text"
          maxlength="100"
          :placeholder="t('AGENT.NAME_PH')"
          @input="set('name', $event.target.value)"
        />
      </label>
      <label class="block">
        <span class="m2-label">{{ t('AGENT.DISPLAY_NAME') }}</span>
        <input
          :value="value.customer_display_name"
          type="text"
          maxlength="30"
          :placeholder="t('AGENT.DISPLAY_NAME_PH')"
          @input="set('customer_display_name', $event.target.value)"
        />
      </label>
    </div>
    <label class="block">
      <span class="m2-label">{{ t('AGENT.OBJECTIVE') }}</span>
      <textarea
        :value="value.objective"
        rows="2"
        maxlength="500"
        :placeholder="t('AGENT.OBJECTIVE_PH')"
        @input="set('objective', $event.target.value)"
      />
    </label>
    <label class="block">
      <span class="m2-label">{{ t('AGENT.CONTEXT') }}</span>
      <textarea
        :value="value.ai_context"
        rows="3"
        :placeholder="t('AGENT.CONTEXT_PH')"
        @input="set('ai_context', $event.target.value)"
      />
    </label>
    <div class="flex items-center gap-3">
      <span class="m2-label !mb-0">{{ t('AGENT.TONE') }}</span>
      <label
        v-for="tone in ['tu', 'usted']"
        :key="tone"
        class="flex items-center gap-1 text-sm"
      >
        <input
          type="radio"
          class="!mb-0"
          :checked="m2.tone === tone"
          @change="setM2('tone', tone)"
        />
        {{ t(`AGENT.TONE_${tone.toUpperCase()}`) }}
      </label>
    </div>
    <div>
      <h4 class="m2-subtitle">{{ t('AGENT.CHANNEL') }}</h4>
      <FichaChannel
        :value="value.channel"
        @input="channel => set('channel', channel)"
      />
    </div>
    <div v-if="canAttend" data-test="attendance">
      <h4 class="m2-subtitle">{{ t('AGENT.ATTEND_TITLE') }}</h4>
      <p class="m2-hint">{{ t('AGENT.ATTEND_HINT') }}</p>
      <div class="flex flex-wrap gap-1.5 mb-3">
        <button
          v-for="inbox in inboxes"
          :key="inbox.id"
          type="button"
          class="px-2.5 py-1 text-xs border rounded-full"
          :disabled="
            !!takenBy[inbox.id] && !value.attendInboxIds.includes(inbox.id)
          "
          :title="
            takenBy[inbox.id]
              ? t('AGENT.INBOX_TAKEN', { name: takenBy[inbox.id] })
              : ''
          "
          :class="
            value.attendInboxIds.includes(inbox.id)
              ? 'border-woot-500 bg-woot-50 text-woot-700 dark:bg-woot-900/30 dark:text-woot-200'
              : 'border-slate-200 text-slate-600 dark:border-slate-700 dark:text-slate-300 disabled:opacity-40'
          "
          @click="toggleInbox(inbox.id)"
        >
          {{ inbox.name }}
        </button>
      </div>
      <label
        class="flex items-center gap-2 text-sm font-medium text-slate-800 dark:text-slate-100"
      >
        <input
          type="checkbox"
          class="!m-0"
          :checked="value.attending"
          @change="setAttending($event.target.checked)"
        />
        {{ t('AGENT.ATTENDING') }}
      </label>
    </div>
  </div>
</template>
