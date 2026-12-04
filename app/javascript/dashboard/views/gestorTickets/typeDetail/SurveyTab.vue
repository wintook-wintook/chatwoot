<!--
  Plan-Organizador-Sectores F1.5 — tipos de Soporte: «Al cerrar», pedir calificación al cliente (field_settings
  ask_rating, por omisión sí). Las órdenes de trabajo lo tienen en su pestaña de Trabajo en campo.
-->
<script>
export default {
  name: 'SurveyTab',
  props: {
    caseType: { type: Object, required: true },
  },
  computed: {
    settings() {
      return this.caseType.field_settings || {};
    },
  },
  methods: {
    async save(value) {
      try {
        await this.$store.dispatch('caseTickets/updateType', {
          id: this.caseType.id,
          field_settings: { ...this.settings, ask_rating: value },
        });
        this.$emitter.emit('newToastMessage', {
          message: this.$t('CASE_TICKETS.SETTINGS.SAVED'),
        });
      } catch (_e) {
        this.$emitter.emit('newToastMessage', {
          message: this.$t('SERVICE_REPORT.ERROR'),
          type: 'error',
        });
      }
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col gap-2 p-4 m-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
  >
    <label class="flex items-center gap-2 mb-0 text-sm">
      <input
        type="checkbox"
        class="m-0"
        :checked="settings.ask_rating !== false"
        data-test="type-ask-rating"
        @change="save($event.target.checked)"
      />
      {{ $t('SERVICE_REPORT.TYPE_SETTINGS.ASK_RATING') }}
    </label>
    <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
      {{ $t('SERVICE_REPORT.TYPE_SETTINGS.ASK_RATING_HINT') }}
    </p>
  </div>
</template>
