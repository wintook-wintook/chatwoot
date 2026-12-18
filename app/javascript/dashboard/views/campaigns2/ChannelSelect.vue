<!--
  Campaña con IA — «¿Por dónde sale?»: la bandeja de WhatsApp o de correo, lo primero del paso 1 (de ella depende si hay
  plantilla, asunto o archivos). Si cambió de canal, avisa qué falta (switchKey: TO_EMAIL | TO_WHATSAPP).
  2026-12-16: sin el módulo «Agentes de IA», WhatsApp sale con 🔒 y al elegirlo solo avisa que el módulo no está activo
  (no se cambia el canal). El correo no tiene límite.
-->
<script>
import { aiAgentsOn, showAiAgentsOff } from 'dashboard/helper/aiAgentsModule';

export default {
  name: 'ChannelSelect',
  props: {
    value: { type: [Number, String], default: '' },
    inboxes: { type: Array, default: () => [] },
    switchKey: { type: String, default: '' },
  },
  emits: ['input'],
  computed: {
    aiAgentsOn() {
      if (!this.$store) return true; // sin la cuenta a la mano, como antes
      return aiAgentsOn(
        this.$store.getters,
        this.$store.getters.getCurrentAccountId
      );
    },
  },
  methods: {
    locked(inbox) {
      return !this.aiAgentsOn && /whatsapp/i.test(inbox.channel_type || '');
    },
    t(key, params) {
      return this.$t(`CAMPAIGNS2.${key}`, params);
    },
    typeName(inbox) {
      return this.t(
        `MESSAGES.TYPES.${inbox.channel_type.replace('Channel::', '')}`
      );
    },
    label(inbox) {
      const text = `${inbox.name} · ${this.typeName(inbox)}`;
      return this.locked(inbox) ? `🔒 ${text}` : text;
    },
    pick(event) {
      const id = event.target.value;
      const inbox = this.inboxes.find(i => i.id === Number(id));
      if (inbox && this.locked(inbox)) {
        event.target.value = this.value || ''; // se queda el canal que tenía
        showAiAgentsOff(this, 'CAMPAIGNS2.CHANNEL');
        return;
      }
      this.$emit('input', id ? Number(id) : '');
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-2">
    <label class="block mb-0" data-test="channel">
      <span class="field-label">{{ t('CHANNEL.TITLE') }}</span>
      <select class="!mb-0" :value="value || ''" @change="pick">
        <option value="">{{ t('MESSAGES.CHANNEL_PICK') }}</option>
        <option v-for="i in inboxes" :key="i.id" :value="i.id">
          {{ label(i) }}
        </option>
      </select>
    </label>
    <p
      v-if="switchKey"
      class="p-3 m-0 text-xs rounded-lg bg-amber-50 text-amber-800 dark:bg-amber-900/20 dark:text-amber-200"
    >
      {{ t(`CHANNEL_SWITCH.${switchKey}`) }}
    </p>
  </div>
</template>
