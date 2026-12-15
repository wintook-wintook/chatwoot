<!--
  Campaña por correo · Ofrecer — la casilla «Repetir el correo anterior» de un recordatorio y, con ella, otro asunto
  (opcional). value: el correo (touches.emails[n]); lo que tenía escrito se queda por si la quitan.
  Backend: TrackingCampaigns::EmailRepeats.
-->
<script>
export default {
  name: 'EmailRepeat',
  props: {
    value: { type: Object, required: true },
    // El asunto que sale si se deja vacío.
    subject: { type: String, default: '' },
  },
  emits: ['input'],
  methods: {
    t(key) {
      return this.$t(`CAMPAIGNS2.EMAIL.REPEAT.${key}`);
    },
    set(changes) {
      this.$emit('input', { ...this.value, ...changes });
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-700"
    data-test="email-repeat"
  >
    <label class="flex items-start gap-2 mb-0 text-sm">
      <input
        type="checkbox"
        class="!m-0 mt-1"
        :checked="!!value.repeat"
        @change="set({ repeat: $event.target.checked })"
      />
      <span>
        {{ t('LABEL') }}
        <span class="block text-xs text-slate-500">{{ t('HINT') }}</span>
      </span>
    </label>
    <label v-if="value.repeat" class="block mb-0">
      <span class="field-label">{{ t('SUBJECT') }}</span>
      <input
        :value="value.subject"
        type="text"
        maxlength="150"
        class="!mb-0"
        :placeholder="subject || t('SUBJECT_PLACEHOLDER')"
        @input="set({ subject: $event.target.value })"
      />
      <span class="block text-xs text-slate-500">
        {{ t('SUBJECT_HINT') }}
      </span>
    </label>
  </div>
</template>
