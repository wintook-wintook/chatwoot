<!--
  Plan-Catalogo-Cotizaciones C1 — Ventas › Catálogo de productos y servicios.
  Un solo catálogo para las cotizaciones (Ventas) y los materiales de las
  órdenes (Servicio). Lo edita Ventas con «Todo»; el resto solo lo consulta.
  El costo solo se muestra con «Ver montos». No se borra: se desactiva.
  Solo la lista de productos: los subcatálogos (categorías, unidades, impuestos, retenciones, listas de precios y
  monedas) están en Catálogos › Catálogos para productos y servicios (ProductCatalogs). Migración CRM Zeus:
  filtro «Por catalogar», estatus y marca de kit en la lista.
-->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import CatalogItemsAPI from 'dashboard/api/catalogItems';
import Spinner from 'shared/components/Spinner.vue';
import CatalogItemForm from './CatalogItemForm.vue';
import { formatMoney } from 'dashboard/helper/caseCommercial';
import { canDo, getUserAccess } from 'dashboard/helper/accessHelper';

// «Inventariable» (como CRM Zeus): product = inventariables (también las refacciones), service = no inventariables.
const KINDS = ['product', 'service'];
// Las pestañas viejas (?tab=parameters…) llevan a Catálogos para productos y servicios.
const OLD_TABS = {
  parameters: 'categories',
  price_lists: 'price_list',
  currencies: 'currencies',
};

export default {
  name: 'CatalogView',
  components: { Spinner, CatalogItemForm },
  data() {
    return {
      items: [],
      count: 0,
      page: 1,
      perPage: 50,
      canEdit: false,
      loading: true,
      tab: 'items',
      uncataloguedCount: 0,
      params: { categories: [], taxes: [], units: [], can_edit: false },
      filters: {
        q: '',
        kind: '',
        category_id: '',
        active: 'true',
        catalog_status: '',
      },
      showForm: false,
      editing: null,
      timer: null,
    };
  },
  computed: {
    ...mapGetters({
      caseSettings: 'caseTickets/getCaseSettings',
      currentUser: 'getCurrentUser',
    }),
    kinds() {
      return KINDS;
    },
    showCost() {
      return canDo(
        getUserAccess(this.currentUser, this.$route.params.accountId),
        'see_amounts'
      );
    },
    defaultCurrency() {
      return (this.caseSettings && this.caseSettings.default_currency) || 'MXN';
    },
    // Para el filtro: cada categoría y, debajo, sus subcategorías.
    categoryOptions() {
      return this.params.categories.flatMap(category => [
        { id: category.id, label: category.name },
        ...category.children.map(child => ({
          id: child.id,
          label: `\u00a0\u00a0· ${child.name}`,
        })),
      ]);
    },
    pages() {
      return Math.max(1, Math.ceil(this.count / this.perPage));
    },
  },
  watch: {
    'filters.kind': 'reload',
    'filters.category_id': 'reload',
    'filters.active': 'reload',
    'filters.catalog_status': 'reload',
  },
  mounted() {
    const section = OLD_TABS[this.$route.query.tab];
    if (section) {
      this.$router.replace({ name: 'product_catalogs', query: { section } });
      return;
    }
    this.$store.dispatch('caseTickets/fetchSettings');
    this.fetch();
    this.fetchParams();
  },
  methods: {
    // Precio variable desde la lista (Quotes::PriceGuard).
    async toggleVariable(item) {
      if (!this.canEdit) return;
      try {
        const { data } = await CatalogItemsAPI.update(item.id, {
          catalog_item: { variable_price: !item.variable_price },
        });
        item.variable_price = data.catalog_item.variable_price;
      } catch {
        useAlert(this.$t('CATALOG.ERROR'));
      }
    },
    // Desde el producto: «Dar de alta otra lista» lleva a Catálogos para productos y servicios › Listas de precios.
    goPriceLists() {
      this.showForm = false;
      this.$router.push({
        name: 'product_catalogs',
        query: { section: 'price_list' },
      });
    },
    reload() {
      this.page = 1;
      this.fetch();
    },
    onSearch() {
      clearTimeout(this.timer);
      this.timer = setTimeout(this.reload, 300);
    },
    async fetch() {
      this.loading = true;
      try {
        const { data } = await CatalogItemsAPI.search({
          ...this.filters,
          page: this.page,
        });
        this.items = data.catalog_items || [];
        this.count = data.meta.count;
        this.perPage = data.meta.per_page;
        this.canEdit = data.meta.can_edit;
        this.uncataloguedCount = data.meta.uncatalogued || 0;
      } catch {
        this.items = [];
      } finally {
        this.loading = false;
      }
    },
    async fetchParams() {
      try {
        const { data } = await CatalogItemsAPI.parameters();
        this.params = data;
      } catch {
        // sin listas: el producto se guarda sin categoría, unidad ni impuesto propio
      }
    },
    // Al cambiar una lista, los productos pueden traer otro texto de categoría o unidad.
    money(value, currency) {
      return value === null || value === undefined
        ? '—'
        : formatMoney(value, currency);
    },
    openNew() {
      this.editing = null;
      this.showForm = true;
    },
    openEdit(item) {
      if (!this.canEdit) return;
      this.editing = item;
      this.showForm = true;
    },
    onSaved() {
      this.showForm = false;
      this.fetch();
      this.fetchParams();
    },
    goTo(page) {
      this.page = page;
      this.fetch();
    },
    async exportCsv() {
      const { data } = await CatalogItemsAPI.exportCsv();
      const url = URL.createObjectURL(data);
      const link = document.createElement('a');
      link.href = url;
      link.download = 'catalogo.csv';
      link.click();
      URL.revokeObjectURL(url);
    },
    async importCsv(event) {
      const [file] = event.target.files || [];
      event.target.value = '';
      if (!file) return;
      try {
        const { data } = await CatalogItemsAPI.importCsv(file);
        useAlert(
          this.$t('CATALOG.IMPORT_DONE', {
            created: data.created,
            updated: data.updated,
          })
        );
        if (data.errors && data.errors.length) {
          const [first] = data.errors;
          useAlert(
            this.$t('CATALOG.IMPORT_ERRORS', {
              count: data.errors.length,
              line: first.line,
              error: first.error,
            })
          );
        }
        this.reload();
        this.fetchParams();
      } catch (error) {
        useAlert(error?.response?.data?.error || this.$t('CATALOG.ERROR'));
      }
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 w-full h-full overflow-hidden bg-white dark:bg-slate-900"
  >
    <header
      class="flex flex-wrap items-start justify-between gap-3 px-6 pt-5 pb-3"
    >
      <div>
        <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
          {{ $t('CATALOG.TITLE') }}
        </h1>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{ $t('CATALOG.DESCRIPTION') }}
        </p>
      </div>
      <div v-if="tab === 'items'" class="flex items-center gap-2">
        <label
          v-if="canEdit"
          v-tooltip="$t('CATALOG.IMPORT_HELP')"
          class="mb-0 cursor-pointer button smooth secondary small"
        >
          {{ $t('CATALOG.IMPORT') }}
          <input
            type="file"
            accept=".csv,text/csv"
            class="hidden"
            @change="importCsv"
          />
        </label>
        <woot-button
          variant="smooth"
          color-scheme="secondary"
          size="small"
          icon="arrow-download"
          @click="exportCsv"
        >
          {{ $t('CATALOG.EXPORT') }}
        </woot-button>
        <woot-button v-if="canEdit" size="small" icon="add" @click="openNew">
          {{ $t('CATALOG.NEW') }}
        </woot-button>
      </div>
    </header>

    <div
      v-if="tab === 'items'"
      class="flex flex-wrap items-center gap-2 px-6 pb-3"
    >
      <input
        v-model="filters.q"
        type="search"
        class="!mb-0 max-w-xs"
        :placeholder="$t('CATALOG.SEARCH')"
        @input="onSearch"
      />
      <select v-model="filters.kind" class="!mb-0 w-44">
        <option value="">{{ $t('CATALOG.STOCK.ALL') }}</option>
        <option v-for="kind in kinds" :key="kind" :value="kind">
          {{ $t(`CATALOG.STOCK.${kind}`) }}
        </option>
      </select>
      <select v-model="filters.category_id" class="!mb-0 w-48">
        <option value="">{{ $t('CATALOG.ALL_CATEGORIES') }}</option>
        <option
          v-for="option in categoryOptions"
          :key="option.id"
          :value="option.id"
        >
          {{ option.label }}
        </option>
      </select>
      <select v-model="filters.active" class="!mb-0 w-36">
        <option v-for="key in ['true', 'false', 'all']" :key="key" :value="key">
          {{ $t(`CATALOG.ACTIVE.${key}`) }}
        </option>
      </select>
      <woot-button
        v-if="uncataloguedCount || filters.catalog_status"
        size="small"
        :variant="filters.catalog_status ? 'solid' : 'smooth'"
        color-scheme="warning"
        @click="
          filters.catalog_status = filters.catalog_status ? '' : 'uncatalogued'
        "
      >
        {{
          $t('CATALOG.ZEUS.UNCATALOGUED_FILTER', { count: uncataloguedCount })
        }}
      </woot-button>
    </div>

    <div v-if="tab === 'items'" class="flex-1 px-6 pb-4 overflow-auto">
      <Spinner v-if="loading" />
      <p
        v-else-if="!items.length"
        class="py-12 text-sm text-center text-slate-500 dark:text-slate-400"
      >
        {{ $t('CATALOG.EMPTY') }}
      </p>
      <table v-else class="w-full text-sm">
        <thead>
          <tr
            class="text-left border-b text-slate-500 dark:text-slate-400 border-slate-50 dark:border-slate-800"
          >
            <th class="px-3 py-2 font-medium">
              {{ $t('CATALOG.COLUMNS.SKU') }}
            </th>
            <th class="px-3 py-2 font-medium">
              {{ $t('CATALOG.COLUMNS.NAME') }}
            </th>
            <th class="px-3 py-2 font-medium">
              {{ $t('CATALOG.STOCK.COLUMN') }}
            </th>
            <th class="px-3 py-2 font-medium">
              {{ $t('CATALOG.COLUMNS.CATEGORY') }}
            </th>
            <th class="px-3 py-2 font-medium">
              {{ $t('CATALOG.COLUMNS.UNIT') }}
            </th>
            <th class="px-3 py-2 font-medium text-right">
              {{ $t('CATALOG.COLUMNS.PRICE') }}
            </th>
            <th v-if="showCost" class="px-3 py-2 font-medium text-right">
              {{ $t('CATALOG.COLUMNS.COST') }}
            </th>
            <th class="px-3 py-2 font-medium">
              {{ $t('CATALOG.COLUMNS.ACTIVE') }}
            </th>
          </tr>
        </thead>
        <tbody class="divide-y divide-slate-50 dark:divide-slate-800">
          <tr
            v-for="item in items"
            :key="item.id"
            :class="{
              'cursor-pointer hover:bg-slate-25 dark:hover:bg-slate-800':
                canEdit,
              'opacity-60': !item.active,
            }"
            @click="openEdit(item)"
          >
            <td class="px-3 py-2 font-mono whitespace-nowrap">
              {{ item.sku || '—' }}
            </td>
            <td class="px-3 py-2 text-slate-800 dark:text-slate-100">
              {{ item.name }}
              <span
                v-if="item.is_kit"
                class="px-1.5 ml-1 text-xs rounded bg-slate-100 dark:bg-slate-700 text-slate-600 dark:text-slate-300"
              >
                {{ $t('CATALOG.ZEUS.KIT_BADGE') }}
              </span>
              <span
                v-if="item.catalog_status === 'uncatalogued'"
                class="px-1.5 ml-1 text-xs rounded bg-amber-50 text-amber-800 dark:bg-amber-900/30 dark:text-amber-200"
              >
                {{ $t('CATALOG.ZEUS.UNCATALOGUED') }}
              </span>
            </td>
            <td class="px-3 py-2 whitespace-nowrap">
              {{
                item.kind === 'service'
                  ? $t('CATALOG.STOCK.NO')
                  : $t('CATALOG.STOCK.YES')
              }}
            </td>
            <td class="px-3 py-2">{{ item.category || '—' }}</td>
            <td class="px-3 py-2">{{ item.unit || '—' }}</td>
            <td class="px-3 py-2 text-right whitespace-nowrap">
              {{ money(item.price, item.currency) }}
              <!-- Precio variable: un clic lo cambia (quien edita el catálogo) -->
              <button
                type="button"
                class="block ml-auto mt-0.5 px-1.5 text-[11px] rounded"
                :class="
                  item.variable_price
                    ? 'bg-green-50 text-green-700 dark:bg-green-900/30 dark:text-green-300'
                    : 'bg-slate-100 text-slate-500 dark:bg-slate-700 dark:text-slate-300'
                "
                :disabled="!canEdit"
                :title="canEdit ? $t('CATALOG.VARIABLE_PRICE.TOGGLE') : ''"
                data-test="catalog-variable-toggle"
                @click.stop="toggleVariable(item)"
              >
                {{
                  item.variable_price
                    ? $t('CATALOG.VARIABLE_PRICE.YES')
                    : $t('CATALOG.VARIABLE_PRICE.NO')
                }}
              </button>
            </td>
            <td v-if="showCost" class="px-3 py-2 text-right whitespace-nowrap">
              {{ money(item.cost, item.currency) }}
            </td>
            <td class="px-3 py-2">
              <fluent-icon
                v-if="item.status === 'active'"
                icon="checkmark"
                size="16"
                class="text-green-600"
              />
              <span v-else class="text-xs whitespace-nowrap text-slate-500">
                {{ $t(`CATALOG.ZEUS.STATUSES.${item.status}`) }}
              </span>
            </td>
          </tr>
        </tbody>
      </table>
      <div
        v-if="pages > 1"
        class="flex items-center justify-end gap-2 pt-3 text-sm"
      >
        <woot-button
          size="tiny"
          variant="clear"
          :disabled="page <= 1"
          icon="chevron-left"
          @click="goTo(page - 1)"
        />
        <span>{{ page }} / {{ pages }}</span>
        <woot-button
          size="tiny"
          variant="clear"
          :disabled="page >= pages"
          icon="chevron-right"
          @click="goTo(page + 1)"
        />
      </div>
    </div>

    <CatalogItemForm
      :show="showForm"
      :item="editing"
      :params="params"
      :default-currency="defaultCurrency"
      :show-cost="showCost"
      @close="showForm = false"
      @saved="onSaved"
      @go-price-lists="goPriceLists"
    />
  </div>
</template>
