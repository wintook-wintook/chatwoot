<!--
  Catálogos › Ventas › Catálogos para productos y servicios — los subcatálogos del producto con el mismo diseño de
  «Catálogos para organización» (menú a la izquierda, el catálogo a la derecha). Antes eran pestañas de
  Productos y servicios:
    Categorías · Unidades de medida · Impuestos · Retenciones   (CatalogParameters, los cambia quien edita el catálogo)
    Listas de precios · Monedas                                  (los de CRM Zeus, los cambia el Administrador)
  ?section=price_list abre en esa (el enlace «Dar de alta otra lista» del producto).
-->
<script>
import CatalogItemsAPI from 'dashboard/api/catalogItems';
import CatalogParameters from './CatalogParameters.vue';
import CrmZeusCatalogs from 'dashboard/views/crmZeus/Catalogs.vue';

const SECTIONS = [
  { id: 'categories', kind: 'params' },
  { id: 'units', kind: 'params' },
  { id: 'transfer', kind: 'params' },
  { id: 'withholding', kind: 'params' },
  { id: 'price_list', kind: 'zeus' },
  { id: 'currencies', kind: 'zeus' },
];

export default {
  name: 'ProductCatalogs',
  components: { CatalogParameters, CrmZeusCatalogs },
  data() {
    const wanted = SECTIONS.find(s => s.id === this.$route.query.section);
    return {
      sections: SECTIONS,
      current: wanted || SECTIONS[0],
      params: { categories: [], taxes: [], units: [], can_edit: false },
    };
  },
  mounted() {
    this.fetchParams();
  },
  methods: {
    async fetchParams() {
      try {
        const { data } = await CatalogItemsAPI.parameters();
        this.params = data;
      } catch {
        // Sin parámetros que mostrar.
      }
    },
    select(section) {
      this.current = section;
      if (this.$route.query.section !== section.id)
        this.$router.replace({ query: { section: section.id } });
    },
    label(section) {
      return this.$t(`CATALOG.PRODUCT_CATALOGS.SECTIONS.${section.id}`);
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 w-full h-full overflow-hidden bg-white dark:bg-slate-900"
  >
    <header class="px-6 pt-5 pb-3">
      <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
        {{ $t('CATALOG.PRODUCT_CATALOGS.TITLE') }}
      </h1>
      <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
        {{ $t('CATALOG.PRODUCT_CATALOGS.DESCRIPTION') }}
      </p>
    </header>
    <div class="flex flex-1 min-h-0 gap-4 px-6 pb-4">
      <nav class="flex flex-col flex-shrink-0 w-52 gap-0.5 overflow-auto">
        <button
          v-for="section in sections"
          :key="section.id"
          type="button"
          class="w-full px-3 py-2 text-sm text-left rounded-md"
          :class="
            current.id === section.id
              ? 'bg-woot-50 text-woot-700 font-medium dark:bg-woot-800/30'
              : 'text-slate-700 hover:bg-slate-50 dark:text-slate-200 dark:hover:bg-slate-800'
          "
          @click="select(section)"
        >
          {{ label(section) }}
        </button>
      </nav>
      <div class="flex-1 min-w-0 overflow-auto">
        <CatalogParameters
          v-if="current.kind === 'params'"
          :key="current.id"
          :params="params"
          :only="current.id"
          @update:params="params = $event"
        />
        <CrmZeusCatalogs
          v-else
          :key="current.id"
          :only="[current.id]"
          :title="label(current)"
          embedded
        />
      </div>
    </div>
  </div>
</template>
