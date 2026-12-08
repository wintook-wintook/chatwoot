<!--
  Plan-Venta-Unidades U1 — Ventas › Inventario de unidades: las unidades por tipo (con las palabras del tipo: «Autos»),
  pestañas por estado con cuántas hay, buscar, precio y los campos del tipo (números por rango, listas y texto que
  contiene), orden, tarjetas con portada y días en inventario. Ruta: unit-inventory.
-->
<script>
import UnitTypesAPI from 'dashboard/api/unitTypes';
import InventoryUnitsAPI from 'dashboard/api/inventoryUnits';
import UnitForm from './UnitForm.vue';
import UnitImport from './UnitImport.vue';

const STATUS_TABS = ['available', 'reserved', 'sold', 'unavailable', 'all'];
const SORTS = ['newest', 'oldest', 'price_asc', 'price_desc'];
const STATUS_CHIP = {
  available: 'bg-green-50 text-green-800',
  reserved: 'bg-yellow-50 text-yellow-800',
  sold: 'bg-slate-100 text-slate-700',
  unavailable: 'bg-red-50 text-red-700',
};

// Un renglón por campo del tipo (Vue 2: tienen que existir para que el v-model responda).
const emptyFilters = type => ({
  priceMin: '',
  priceMax: '',
  fields: Object.fromEntries(
    (type?.fields || [])
      .filter(f => f.type !== 'date')
      .map(f => [f.key, { min: '', max: '', has: '' }])
  ),
});

export default {
  name: 'UnitInventory',
  components: { UnitForm, UnitImport },
  data() {
    return {
      STATUS_TABS,
      SORTS,
      STATUS_CHIP,
      types: [],
      typeId: null,
      status: 'available',
      q: '',
      sort: 'newest',
      filters: emptyFilters(),
      showFilters: false,
      units: [],
      total: 0,
      counts: {},
      page: 1,
      canEdit: false,
      loading: true,
      editing: null,
      importing: false,
      timer: null,
    };
  },
  computed: {
    activeTypes() {
      return this.types.filter(t => t.active);
    },
    type() {
      return this.types.find(t => t.id === this.typeId) || null;
    },
    // Con un solo tipo, la pantalla habla con sus palabras («Autos»).
    title() {
      if (this.type) return this.type.plural_name;
      if (this.activeTypes.length === 1) return this.activeTypes[0].plural_name;
      return this.$t('UNIT_SALES.INVENTORY.TITLE');
    },
    filterFields() {
      return (this.type?.fields || []).filter(f => f.type !== 'date');
    },
    hasMore() {
      return this.units.length < this.total;
    },
    statusTotal() {
      return Object.values(this.counts).reduce((sum, n) => sum + n, 0);
    },
  },
  watch: {
    q() {
      this.debounced();
    },
    filters: {
      deep: true,
      handler() {
        this.debounced();
      },
    },
    status() {
      this.load();
    },
    sort() {
      this.load();
    },
    typeId() {
      this.filters = emptyFilters(this.type);
      this.load();
    },
  },
  async mounted() {
    try {
      const { data } = await UnitTypesAPI.list();
      this.types = data.unit_types;
    } catch {
      this.types = [];
    }
    // Con un solo tipo se elige solo (el watch de typeId carga).
    if (this.activeTypes.length === 1) this.typeId = this.activeTypes[0].id;
    else this.load();
  },
  beforeDestroy() {
    clearTimeout(this.timer);
  },
  methods: {
    t(key, params) {
      return this.$t(`UNIT_SALES.INVENTORY.${key}`, params);
    },
    debounced() {
      clearTimeout(this.timer);
      this.timer = setTimeout(() => this.load(), 300);
    },
    params() {
      const fields = {};
      Object.entries(this.filters.fields).forEach(([key, value]) => {
        const clean = Object.fromEntries(
          Object.entries(value).filter(([, v]) => v !== '' && v !== null)
        );
        if (Object.keys(clean).length) fields[key] = clean;
      });
      const price = {};
      if (this.filters.priceMin !== '') price.min = this.filters.priceMin;
      if (this.filters.priceMax !== '') price.max = this.filters.priceMax;
      return {
        unit_type_id: this.typeId || undefined,
        status: this.status === 'all' ? undefined : this.status,
        q: this.q || undefined,
        sort: this.sort,
        price: Object.keys(price).length ? price : undefined,
        fields: Object.keys(fields).length ? fields : undefined,
        page: this.page,
      };
    },
    async load(more = false) {
      if (!this.types.length) {
        this.loading = false;
        return;
      }
      this.loading = true;
      this.page = more ? this.page + 1 : 1;
      try {
        const { data } = await InventoryUnitsAPI.list(this.params());
        this.units = more
          ? [...this.units, ...data.inventory_units]
          : data.inventory_units;
        this.total = data.total;
        this.counts = data.counts;
        this.canEdit = data.can_edit;
      } finally {
        this.loading = false;
      }
    },
    clearFilters() {
      this.q = '';
      this.filters = emptyFilters(this.type);
    },
    typeOf(unit) {
      return this.types.find(t => t.id === unit.unit_type_id);
    },
    price(unit) {
      if (unit.price === null || unit.price === undefined)
        return this.t('NO_PRICE');
      return new Intl.NumberFormat('es-MX', {
        style: 'currency',
        currency: unit.currency || 'MXN',
        maximumFractionDigits: 0,
      }).format(unit.price);
    },
    // Lo que no va en el título: los primeros datos del tipo («45,000 km · Manual»).
    details(unit) {
      const type = this.typeOf(unit);
      return (type?.fields || [])
        .filter(f => !f.title && unit.values[f.key] !== undefined)
        .slice(0, 3)
        .map(f => `${f.label}: ${unit.values[f.key]}`)
        .join(' · ');
    },
    countFor(tab) {
      return tab === 'all' ? this.statusTotal : this.counts[tab] || 0;
    },
    saved() {
      this.load();
    },
    deleted() {
      this.editing = null;
      this.load();
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 w-full h-full overflow-auto bg-slate-25 dark:bg-slate-900"
  >
    <header
      class="flex flex-wrap items-center justify-between gap-3 px-6 pt-5 pb-3"
    >
      <div>
        <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
          {{ title }}
        </h1>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{ t('SUBTITLE') }}
        </p>
      </div>
      <div v-if="types.length" class="flex gap-2">
        <woot-button
          variant="smooth"
          color-scheme="secondary"
          icon="arrow-download"
          @click="importing = true"
        >
          {{ t('IMPORT') }}
        </woot-button>
        <woot-button v-if="canEdit" icon="add" @click="editing = {}">
          {{ t('NEW') }}
        </woot-button>
      </div>
    </header>

    <div
      v-if="!loading && !types.length"
      class="p-4 mx-6 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700 max-w-2xl"
    >
      <p class="m-0 text-sm">{{ t('NO_TYPES') }}</p>
      <router-link class="text-sm text-woot-600" :to="{ name: 'unit_types' }">
        {{ `${t('NO_TYPES_LINK')} →` }}
      </router-link>
    </div>

    <div v-else class="flex flex-col gap-3 px-6 pb-8">
      <!-- Tipo -->
      <div v-if="activeTypes.length > 1" class="flex flex-wrap gap-2">
        <button
          class="px-3 py-1 text-sm rounded-full border"
          :class="
            typeId === null
              ? 'bg-woot-500 text-white border-woot-500'
              : 'border-slate-200 dark:border-slate-600'
          "
          @click="typeId = null"
        >
          {{ t('ALL_TYPES') }}
        </button>
        <button
          v-for="item in activeTypes"
          :key="item.id"
          class="px-3 py-1 text-sm rounded-full border"
          :class="
            typeId === item.id
              ? 'bg-woot-500 text-white border-woot-500'
              : 'border-slate-200 dark:border-slate-600'
          "
          @click="typeId = item.id"
        >
          {{ item.plural_name }}
        </button>
      </div>

      <!-- Estado -->
      <div
        class="flex flex-wrap gap-4 border-b border-slate-100 dark:border-slate-700"
      >
        <button
          v-for="tab in STATUS_TABS"
          :key="tab"
          class="pb-2 text-sm -mb-px border-b-2"
          :class="
            status === tab
              ? 'border-woot-500 text-woot-700 font-medium'
              : 'border-transparent text-slate-600 dark:text-slate-300'
          "
          @click="status = tab"
        >
          {{ $t(`UNIT_SALES.STATUS_TABS.${tab}`) }} ({{ countFor(tab) }})
        </button>
      </div>

      <!-- Filtros -->
      <div class="flex flex-wrap items-end gap-2">
        <input
          v-model="q"
          type="search"
          class="!mb-0 w-72"
          :placeholder="t('SEARCH')"
        />
        <input
          v-model="filters.priceMin"
          type="number"
          min="0"
          class="!mb-0 w-36"
          :placeholder="t('PRICE_MIN')"
        />
        <input
          v-model="filters.priceMax"
          type="number"
          min="0"
          class="!mb-0 w-36"
          :placeholder="t('PRICE_MAX')"
        />
        <select v-model="sort" class="!mb-0 w-48">
          <option v-for="s in SORTS" :key="s" :value="s">
            {{ t(`SORT.${s}`) }}
          </option>
        </select>
        <woot-button
          v-if="filterFields.length"
          variant="link"
          size="small"
          @click="showFilters = !showFilters"
        >
          {{ showFilters ? t('LESS_FILTERS') : t('MORE_FILTERS') }}
        </woot-button>
        <woot-button variant="link" size="small" @click="clearFilters">
          {{ t('CLEAR') }}
        </woot-button>
      </div>
      <div
        v-if="showFilters && type && filterFields.length"
        class="flex flex-wrap items-end gap-2"
      >
        <template v-for="field in filterFields">
          <template v-if="field.type === 'number'">
            <input
              :key="`${field.key}-min`"
              v-model="filters.fields[field.key].min"
              type="number"
              class="!mb-0 w-36"
              :placeholder="t('MIN', { label: field.label })"
            />
            <input
              :key="`${field.key}-max`"
              v-model="filters.fields[field.key].max"
              type="number"
              class="!mb-0 w-36"
              :placeholder="t('MAX', { label: field.label })"
            />
          </template>
          <select
            v-else-if="field.type === 'list'"
            :key="field.key"
            v-model="filters.fields[field.key].has"
            class="!mb-0 w-44"
          >
            <option value="">{{ t('ANY', { label: field.label }) }}</option>
            <option v-for="o in field.options" :key="o" :value="o">
              {{ o }}
            </option>
          </select>
          <input
            v-else
            :key="field.key"
            v-model="filters.fields[field.key].has"
            type="text"
            class="!mb-0 w-44"
            :placeholder="t('HAS', { label: field.label })"
          />
        </template>
      </div>

      <!-- Unidades -->
      <p v-if="!loading && !units.length" class="m-0 text-sm text-slate-500">
        {{ t('EMPTY') }}
      </p>
      <div class="grid gap-3 grid-cols-[repeat(auto-fill,minmax(15rem,1fr))]">
        <button
          v-for="unit in units"
          :key="unit.id"
          type="button"
          class="flex flex-col overflow-hidden text-left bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700 hover:shadow"
          @click="editing = unit"
        >
          <img
            v-if="unit.cover_url"
            :src="unit.cover_url"
            class="object-cover w-full h-36"
            alt=""
          />
          <div v-else class="w-full h-36 bg-slate-50 dark:bg-slate-700" />
          <div class="flex flex-col gap-1 p-3">
            <div class="flex items-start justify-between gap-2">
              <p class="m-0 text-sm font-semibold">{{ unit.title }}</p>
              <span
                class="px-2 py-0.5 text-xs rounded-full whitespace-nowrap"
                :class="STATUS_CHIP[unit.status]"
              >
                {{ $t(`UNIT_SALES.STATUS.${unit.status}`) }}
              </span>
            </div>
            <p
              class="m-0 text-base font-bold text-slate-800 dark:text-slate-100"
            >
              {{ price(unit) }}
            </p>
            <p v-if="details(unit)" class="m-0 text-xs text-slate-500">
              {{ details(unit) }}
            </p>
            <p class="m-0 text-xs text-slate-500">
              <span v-if="unit.code">{{ unit.code }} · </span>
              <span v-if="unit.location">{{ unit.location }} · </span>
              {{ t('DAYS', { n: unit.days_listed }) }}
            </p>
          </div>
        </button>
      </div>
      <div v-if="units.length" class="flex items-center gap-3">
        <span class="text-xs text-slate-500">
          {{ t('COUNT', { shown: units.length, total }) }}
        </span>
        <woot-button
          v-if="hasMore"
          variant="smooth"
          size="small"
          :is-loading="loading"
          @click="load(true)"
        >
          {{ t('LOAD_MORE') }}
        </woot-button>
      </div>
    </div>

    <UnitForm
      v-if="editing"
      :unit="editing.id ? editing : null"
      :types="types"
      :default-type-id="typeId"
      :can-edit="canEdit"
      @saved="saved"
      @deleted="deleted"
      @close="editing = null"
    />
    <UnitImport
      v-if="importing"
      :types="activeTypes"
      :default-type-id="typeId"
      :can-edit="canEdit"
      @imported="load()"
      @close="importing = false"
    />
  </div>
</template>
