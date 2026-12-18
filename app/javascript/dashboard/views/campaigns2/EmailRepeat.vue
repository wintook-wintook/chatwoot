<!--
  Campaña por correo — el asunto propio de un recordatorio (opcional, en todas las campañas por correo desde 2026-12-18)
  y, en Ofrecer y Generar citas, la casilla «Repetir el correo anterior». value: el correo (touches.emails[n]); lo que tenía escrito se queda por si la quitan.
  Backend: TrackingCampaigns::EmailRepeats.
-->
<script>
import InfoTip from 'dashboard/components/widgets/InfoTip.vue';

export default {
  name: 'EmailRepeat',
  components: { InfoTip },
  props: {
    value: { type: Object, required: true },
    // El asunto que sale si se deja vacío.
    subject: { type: String, default: '' },
    // Ofrecer y Generar citas: puede repetir el correo anterior.
    canRepeat: { type: Boolean, default: true },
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
    <label v-if="canRepeat" class="flex items-start gap-2 mb-0 text-sm">
      <input
        type="checkbox"
        class="!m-0 mt-1"
        :checked="!!value.repeat"
        @change="set({ repeat: $event.target.checked })"
      />
      <span>
        {{ t('LABEL') }}
        <InfoTip :text="t('HINT')" />
      </span>
    </label>
    <label class="block mb-0" data-test="email-repeat-subject">
      <span class="field-label">
        {{ t('SUBJECT') }}
        <InfoTip :text="t('SUBJECT_HINT')" />
      </span>
      <input
        :value="value.subject"
        type="text"
        maxlength="150"
        class="!mb-0"
        :placeholder="subject || t('SUBJECT_PLACEHOLDER')"
        @input="set({ subject: $event.target.value })"
      />
    </label>
  </div>
</template>
