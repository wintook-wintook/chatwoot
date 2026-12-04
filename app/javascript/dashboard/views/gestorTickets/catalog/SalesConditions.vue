<!--
  Catálogos › Condiciones de venta: en una sola opción, las dos listas de condiciones de las cotizaciones en
  pestañas (como Productos y servicios | Parámetros): Condiciones de pago y Condiciones generales. La pestaña va en
  la dirección (?tab=general) para que al recargar o compartir abra en la misma.
-->
<script>
import PaymentTerms from './PaymentTerms.vue';
import GeneralConditions from './GeneralConditions.vue';

const TABS = ['payment', 'general'];

export default {
  name: 'SalesConditions',
  components: { PaymentTerms, GeneralConditions },
  data() {
    return { tabs: TABS };
  },
  computed: {
    tab() {
      return TABS.includes(this.$route.query.tab)
        ? this.$route.query.tab
        : 'payment';
    },
  },
  methods: {
    select(index) {
      const tab = TABS[index];
      if (tab === this.tab) return;
      this.$router.replace({
        query: {
          ...this.$route.query,
          tab: tab === 'payment' ? undefined : tab,
        },
      });
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 w-full h-full overflow-hidden bg-white dark:bg-slate-900"
  >
    <header class="flex items-start gap-2 px-6 pt-5 pb-3">
      <woot-sidemenu-icon />
      <div>
        <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
          {{ $t('SALES_CONDITIONS.TITLE') }}
        </h1>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{ $t('SALES_CONDITIONS.DESCRIPTION') }}
        </p>
      </div>
    </header>

    <woot-tabs class="px-6 mb-3" :index="tabs.indexOf(tab)" @change="select">
      <woot-tabs-item
        v-for="(key, i) in tabs"
        :key="key"
        :index="i"
        :name="$t(`SALES_CONDITIONS.TABS.${key.toUpperCase()}`)"
        :show-badge="false"
      />
    </woot-tabs>

    <PaymentTerms v-if="tab === 'payment'" embedded class="flex-1" />
    <GeneralConditions v-else embedded class="flex-1" />
  </div>
</template>
