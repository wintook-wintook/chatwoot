<!--
  Ajustes › Portales — los dos portales en un solo lugar:
    Portal de servicio   la puerta pública: quien no está identificado abre una solicitud o consulta con su folio
    Portal del cliente   la «casa» de cada cliente (/cliente): sus casos y órdenes, cotizaciones, tareas y equipos
  El Centro de ayuda (artículos) se queda en Agentes IA y se liga desde el Portal del cliente.
  Ruta: tickets/portals (?tab=client para la segunda pestaña).
-->
<script>
import Portals from './Portals.vue';
import ClientPortalSettings from './ClientPortalSettings.vue';

const TABS = ['service', 'client'];

export default {
  name: 'PortalsHub',
  components: { Portals, ClientPortalSettings },
  data() {
    return { TABS };
  },
  computed: {
    tab() {
      return TABS.includes(this.$route.query.tab)
        ? this.$route.query.tab
        : 'service';
    },
  },
  methods: {
    go(tab) {
      if (tab === this.tab) return;
      this.$router.replace({ query: { ...this.$route.query, tab } });
    },
  },
};
</script>

<template>
  <div class="flex flex-col flex-1 w-full h-full overflow-auto">
    <nav
      class="flex gap-1 px-6 pt-4 border-b border-slate-100 dark:border-slate-700"
    >
      <button
        v-for="key in TABS"
        :key="key"
        type="button"
        class="px-3 py-2 -mb-px text-sm !border-0 !border-b-2 !border-solid !rounded-none !bg-transparent"
        :class="
          tab === key
            ? 'border-woot-500 text-woot-700 dark:text-woot-300 font-medium'
            : 'border-transparent text-slate-600 dark:text-slate-300'
        "
        @click="go(key)"
      >
        {{ $t(`CASE_TICKETS.PORTALS.TABS.${key.toUpperCase()}`) }}
      </button>
    </nav>
    <Portals v-if="tab === 'service'" />
    <ClientPortalSettings v-else />
  </div>
</template>
