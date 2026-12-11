<script>
import WootReports from './components/WootReports.vue';
import AttentionByUser from './components/AttentionByUser.vue';

// Informes › Por usuario (2026-12-07): arriba la tabla de todo el equipo; abajo, las gráficas de una persona.
export default {
  components: {
    WootReports,
    AttentionByUser,
  },
};
</script>

<template>
  <div class="flex-1 overflow-auto">
    <div class="px-4 pt-4">
      <AttentionByUser />
    </div>
    <WootReports
      key="agent-reports"
      type="agent"
      getter-key="agents/getAgents"
      action-key="agents/get"
      :download-button-label="$t('REPORT.DOWNLOAD_AGENT_REPORTS')"
    />
  </div>
</template>
