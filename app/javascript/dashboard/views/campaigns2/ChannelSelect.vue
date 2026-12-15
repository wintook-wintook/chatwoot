<!--
  Campaña con IA — «¿Por dónde sale?»: la bandeja de WhatsApp o de correo, lo primero del paso 1 (de ella depende si hay
  plantilla, asunto o archivos). Si cambió de canal, avisa qué falta (switchKey: TO_EMAIL | TO_WHATSAPP).
-->
<script>
export default {
  name: 'ChannelSelect',
  props: {
    value: { type: [Number, String], default: '' },
    inboxes: { type: Array, default: () => [] },
    switchKey: { type: String, default: '' },
  },
  emits: ['input'],
  methods: {
    t(key, params) {
      return this.$t(`CAMPAIGNS2.${key}`, params);
    },
    typeName(inbox) {
      return this.t(
        `MESSAGES.TYPES.${inbox.channel_type.replace('Channel::', '')}`
      );
    },
    pick(event) {
      const id = event.target.value;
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
          {{ `${i.name} · ${typeName(i)}` }}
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
