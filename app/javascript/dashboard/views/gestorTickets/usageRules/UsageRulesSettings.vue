<!--
  Ajustes › Reglas de uso: dos pestañas. «Reglas a auditar» (qué se revisa a cada usuario) y
  «Puntaje de tareas» (cómo se ordena Mi día; antes era la opción propia «Puntaje de tareas»).
  La pestaña va en la dirección (?tab=reglas|puntaje).
-->
<script>
import UsageRulesConfig from './UsageRulesConfig.vue';
import TaskPriorityConfig from '../TaskPriorityConfig.vue';

const TABS = ['reglas', 'puntaje'];

export default {
  name: 'UsageRulesSettings',
  components: { UsageRulesConfig, TaskPriorityConfig },
  computed: {
    tab() {
      const { tab } = this.$route.query || {};
      return TABS.includes(tab) ? tab : TABS[0];
    },
    tabIndex() {
      return TABS.indexOf(this.tab);
    },
    tabs() {
      return TABS;
    },
  },
  methods: {
    onTab(index) {
      const tab = TABS[index];
      if (tab === this.tab) return;
      this.$router.replace({ query: { ...this.$route.query, tab } });
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 w-full h-full overflow-hidden bg-slate-25 dark:bg-slate-900"
  >
    <div
      class="flex flex-col flex-shrink-0 gap-2 px-6 pt-4 bg-white dark:bg-slate-900"
    >
      <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
        {{ $t('CASE_TICKETS.USAGE_RULES.PAGE_TITLE') }}
      </h1>
      <woot-tabs :index="tabIndex" @change="onTab">
        <woot-tabs-item
          v-for="(key, i) in tabs"
          :key="key"
          :index="i"
          :name="$t(`CASE_TICKETS.USAGE_RULES.TABS.${key}`)"
          :show-badge="false"
        />
      </woot-tabs>
    </div>
    <UsageRulesConfig v-if="tab === 'reglas'" />
    <TaskPriorityConfig v-else embedded />
  </div>
</template>
