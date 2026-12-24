<!--
  Investigador de soporte (docs/soporte_eficiente_plan.md F7): «Investigar» en
  la barra del caso. Solo la cuenta de Kontrolya, y solo si el caso dice de qué
  empresa es. Corre en segundo plano: se pregunta cada 5 s cómo va y al terminar
  avisa para recargar las notas.
-->
<script>
import CaseNotesAPI from 'dashboard/api/caseNotes';

const POLL_MS = 5000;

export default {
  name: 'CaseInvestigateButton',
  props: {
    ticketId: { type: [Number, String], required: true },
  },
  data() {
    return { investigable: false, investigating: false };
  },
  watch: {
    ticketId() {
      this.investigable = false;
      this.investigating = false;
      this.checkInvestigation();
    },
  },
  mounted() {
    this.checkInvestigation();
  },
  beforeDestroy() {
    clearTimeout(this.investigationTimer);
  },
  methods: {
    async checkInvestigation() {
      clearTimeout(this.investigationTimer);
      const ticketId = this.ticketId;
      try {
        const { data } = await CaseNotesAPI.getInvestigation(ticketId);
        if (ticketId !== this.ticketId) return;
        this.investigable = data.available;
        this.followInvestigation(data.investigation);
      } catch (e) {
        // Un corte de red no detiene la investigación: se vuelve a preguntar.
        if (this.investigating) this.scheduleCheck();
      }
    },
    scheduleCheck() {
      this.investigationTimer = setTimeout(this.checkInvestigation, POLL_MS);
    },
    followInvestigation(investigation) {
      const wasRunning = this.investigating;
      this.investigating = investigation?.status === 'running';
      if (this.investigating) {
        this.scheduleCheck();
        return;
      }
      if (!wasRunning) return;

      if (investigation?.status === 'finished') {
        this.$emit('done');
        this.toast(this.$t('CASE_TICKETS.INVESTIGATION.DONE'));
      } else {
        this.toast(investigation?.error);
      }
    },
    async investigate() {
      if (this.investigating) return;
      this.investigating = true;
      try {
        const { data } = await CaseNotesAPI.startInvestigation(this.ticketId);
        this.followInvestigation(data.investigation);
      } catch (e) {
        this.investigating = false;
        this.toast(
          e.response?.data?.error || this.$t('CASE_TICKETS.INVESTIGATION.ERROR')
        );
      }
    },
    toast(message) {
      if (message) this.$emitter.emit('newToastMessage', { message });
    },
  },
};
</script>

<template>
  <woot-button
    v-if="investigable"
    v-tooltip.bottom="$t('CASE_TICKETS.INVESTIGATION.HINT')"
    size="small"
    variant="smooth"
    icon="wand"
    data-test="case-investigate"
    :is-loading="investigating"
    :is-disabled="investigating"
    @click="investigate"
  >
    {{
      investigating
        ? $t('CASE_TICKETS.INVESTIGATION.RUNNING')
        : $t('CASE_TICKETS.INVESTIGATION.ACTION')
    }}
  </woot-button>
</template>
