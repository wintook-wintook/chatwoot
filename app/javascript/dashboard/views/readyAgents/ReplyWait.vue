<!--
  «Esperar antes de contestar» (los agentes listos; Functions::Extras reply_wait, Motor2.wait_for): segundos que el
  agente espera por si el cliente manda varios mensajes seguidos. v-model: segundos (15 por omisión).
-->
<script>
export const REPLY_WAITS = [3, 5, 8, 15, 30];

export default {
  name: 'ReplyWait',
  model: { prop: 'value', event: 'input' },
  props: {
    value: { type: [Number, String], default: 15 },
  },
  emits: ['input'],
  computed: {
    seconds() {
      return Number(this.value) || 15;
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`READY_AGENTS.REPLY_WAIT.${key}`, params);
    },
  },
};
</script>

<template>
  <label class="block" data-test="reply-wait">
    <span class="field-label">{{ t('LABEL') }}</span>
    <select
      :value="seconds"
      @change="$emit('input', Number($event.target.value))"
    >
      <option v-for="s in [3, 5, 8, 15, 30]" :key="s" :value="s">
        {{ t(`OPTIONS.${s}`) }}
      </option>
    </select>
    <span class="block mt-1 text-xs text-slate-500">{{ t('HINT') }}</span>
  </label>
</template>
