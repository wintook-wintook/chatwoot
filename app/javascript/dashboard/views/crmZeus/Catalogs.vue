<!--
  CrmZeus O2 — Catálogos de organizaciones (los cambia el Administrador; los demás
  solo los consultan): tipo de cliente, calificación, giro, origen, zona, cobrador,
  vendedores (con su agente de Wintook), condiciones de pago (con plazos), monedas,
  países y estados (por país); y los de artículos: listas de precios, grupos de líneas,
  líneas, unidades (con clave SAT), impuestos, almacenes (K0.1: el principal es
  siempre uno y es el que propone la cotización) y características con sus valores (K0.3). Lo que ya se usa no se borra: se
  desactiva; un país o estado cuyas ciudades usa una dirección no se puede borrar.
-->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import CrmCatalogs from 'dashboard/api/crmCatalogs';
import Spinner from 'shared/components/Spinner.vue';
import QuoteSeriesPanel from './QuoteSeriesPanel.vue';
import QuoteSettingsPanel from './QuoteSettingsPanel.vue';
import SyncPanel from './SyncPanel.vue';
import {
  ARTICLE_LOOKUP_KINDS,
  LOOKUP_KINDS,
  crmAccess,
  defaultId,
  errorMessage,
} from './crmHelpers';

// resource = ruta de la API · key = nombre del parámetro · hasActive / hasDefault =
// si el catálogo tiene «activo» / «predeterminado» (países y estados no los tienen todos)
// · group = sección de la lista de la izquierda.
const lookup = (kind, group) => ({
  id: kind,
  resource: 'lookups',
  key: 'lookup',
  kind,
  group,
});
const CATALOGS = [
  ...LOOKUP_KINDS.map(kind => lookup(kind, 'organizations')),
  lookup('file_category', 'organizations'), // Expediente del cliente (2026-12-10)
  { id: 'sellers', resource: 'sellers', key: 'seller', group: 'organizations' },
  {
    id: 'payment_terms',
    resource: 'payment_terms',
    key: 'payment_term',
    group: 'organizations',
  },
  {
    id: 'currencies',
    resource: 'currencies',
    key: 'currency',
    group: 'organizations',
  },
  ...ARTICLE_LOOKUP_KINDS.map(kind => lookup(kind, 'articles')),
  {
    id: 'article_lines',
    resource: 'article_lines',
    key: 'article_line',
    group: 'articles',
  },
  { id: 'units', resource: 'units', key: 'unit', group: 'articles' },
  { id: 'taxes', resource: 'taxes', key: 'tax', group: 'articles' },
  {
    id: 'warehouses',
    resource: 'warehouses',
    key: 'warehouse',
    group: 'articles',
  },
  // K0.3 — sin «activo» ni «predeterminado» (como master2); los valores se capturan dentro.
  {
    id: 'characteristics',
    resource: 'characteristics',
    key: 'characteristic',
    hasActive: false,
    hasDefault: false,
    group: 'articles',
  },
  {
    id: 'countries',
    resource: 'countries',
    key: 'country',
    hasActive: false,
    group: 'locations',
  },
  {
    id: 'states',
    resource: 'states',
    key: 'state',
    hasActive: false,
    hasDefault: false,
    group: 'locations',
  },
  // ABC de ciudades (master2 catalogs/cities): por país y estado; la predeterminada se
  // propone en las direcciones nuevas. Siguen dándose de alta al vuelo en la dirección.
  {
    id: 'cities',
    resource: 'cities',
    key: 'city',
    hasActive: false,
    group: 'locations',
  },
  // CrmZeus Q2/Q3.1 — pantallas propias (`panel` = componente), no el ABC genérico.
  { id: 'quote_series', panel: 'QuoteSeriesPanel', group: 'quotes' },
  { id: 'quote_settings', panel: 'QuoteSettingsPanel', group: 'quotes' },
  // CrmZeus S1 — sincronización desde el ERP (como syncUM de master2).
  { id: 'erp_sync', panel: 'SyncPanel', group: 'erp' },
];
const GROUPS = ['organizations', 'articles', 'quotes', 'locations', 'erp'];
// Ícono de cada sección de la lista de la izquierda.
const GROUP_ICONS = {
  organizations: 'building-bank',
  articles: 'tag',
  quotes: 'document',
  locations: 'location',
  erp: 'arrow-clockwise',
};
// Largo máximo del nombre por catálogo (el de la base); el resto, 100.
const NAME_MAX = {
  countries: 50,
  states: 50,
  cities: 50,
  article_lines: 50,
  units: 20,
  taxes: 30,
  warehouses: 50,
  characteristics: 60,
};

// Rails borra un plazo existente con `_destroy` (accepts_nested_attributes_for).
const DESTROY = '_destroy';

const BLANKS = {
  lookups: () => ({ name: '', is_default: false, active: true }),
  sellers: () => ({
    name: '',
    user_id: '',
    notes: '',
    is_default: false,
    active: true,
  }),
  payment_terms: () => ({
    name: '',
    early_payment_discount_percent: 0,
    early_payment_days: 0,
    installments: [],
    is_default: false,
    active: true,
  }),
  currencies: () => ({
    name: '',
    iso_code: '',
    symbol: '',
    amount_in_words: '',
    is_local: false,
    fixed_exchange_rate: '',
    is_default: false,
    active: true,
  }),
  countries: () => ({
    name: '',
    abbreviation: '',
    iso_code: '',
    is_default: false,
  }),
  states: () => ({ name: '', abbreviation: '' }),
  cities: () => ({ name: '', state_id: '', is_default: false }),
  article_lines: () => ({
    name: '',
    key: '',
    group_id: '',
    is_default: false,
    active: true,
  }),
  units: () => ({ name: '', sat_key: '', is_default: false, active: true }),
  taxes: () => ({
    name: '',
    tax_type: 'vat',
    percent: 0,
    is_default: false,
    active: true,
  }),
  characteristics: () => ({ name: '', values: [] }),
  warehouses: () => ({
    name: '',
    short_name: '',
    is_default: false,
    active: true,
  }),
};

export default {
  name: 'CrmZeusCatalogs',
  components: { Spinner, QuoteSeriesPanel, QuoteSettingsPanel, SyncPanel },
  props: {
    // Migración CRM Zeus F3: solo estos catálogos (Catálogos › Organizaciones de Kontrolya) y su título.
    only: { type: Array, default: null },
    title: { type: String, default: '' },
    // Dentro de otra pantalla con su propio menú (Catálogos para productos y servicios): sin título ni menú lateral.
    embedded: { type: Boolean, default: false },
  },
  data() {
    const catalogs = this.only
      ? CATALOGS.filter(catalog => this.only.includes(catalog.id))
      : CATALOGS;
    return {
      catalogs,
      current: catalogs[0],
      items: [],
      loading: true,
      form: null,
      saving: false,
      countries: [],
      countryId: null,
      stateId: null,
      lineGroups: [],
      taxTypes: [],
    };
  },
  computed: {
    ...mapGetters({
      currentUser: 'getCurrentUser',
      agents: 'agents/getAgents',
    }),
    isAdmin() {
      return crmAccess(this.currentUser, this.$route.params.accountId).isAdmin;
    },
    resource() {
      return this.current.resource;
    },
    hasActive() {
      return this.current.hasActive !== false;
    },
    hasDefault() {
      return this.current.hasDefault !== false;
    },
    // En almacenes, «predeterminado» es el principal de master2: siempre hay uno y no se desmarca.
    isWarehouses() {
      return this.resource === 'warehouses';
    },
    lockedMain() {
      return (
        this.isWarehouses && !!this.form && !!this.form.id && this.form.wasMain
      );
    },
    defaultColumn() {
      return this.isWarehouses ? 'MAIN' : 'DEFAULT';
    },
    // Ciudades de un país sin estados: no se pueden agregar ni listar.
    noStatesForCities() {
      return this.resource === 'cities' && !this.stateId;
    },
    isGeo() {
      return ['countries', 'states'].includes(this.resource);
    },
    groupedCatalogs() {
      return GROUPS.map(group => ({
        group,
        icon: GROUP_ICONS[group],
        items: this.catalogs.filter(catalog => catalog.group === group),
      })).filter(section => section.items.length);
    },
    nameMax() {
      return NAME_MAX[this.resource] || 100;
    },
    deleteDescription() {
      const keys = {
        countries: 'CONFIRM_DELETE_COUNTRY',
        states: 'CONFIRM_DELETE_STATE',
        cities: 'CONFIRM_DELETE_CITY',
        warehouses: 'CONFIRM_DELETE_WAREHOUSE',
        characteristics: 'CONFIRM_DELETE_CHARACTERISTIC',
      };
      return this.$t(
        `CRM_ZEUS.CATALOGS.${keys[this.resource] || 'CONFIRM_DELETE'}`,
        {
          name: this.form ? this.form.name : '',
          catalog: this.label(this.current),
        }
      );
    },
    installmentsTotal() {
      if (!this.form || !this.form.installments) return 0;
      return this.form.installments
        .filter(item => !item[DESTROY])
        .reduce((sum, item) => sum + Number(item.percent || 0), 0);
    },
  },
  mounted() {
    this.$store.dispatch('agents/get');
    this.fetch();
  },
  methods: {
    label(catalog) {
      return this.$t(`CRM_ZEUS.CATALOGS.NAMES.${catalog.id.toUpperCase()}`);
    },
    // «zona», «moneda», «condición de pago»… para «Agregar / Editar / Eliminar ___».
    singular(catalog) {
      return this.$t(`CRM_ZEUS.CATALOGS.SINGULAR.${catalog.id.toUpperCase()}`);
    },
    select(catalog) {
      this.current = catalog;
      this.form = null;
      this.fetch();
    },
    async fetchCountries() {
      const { data } = await CrmCatalogs.list('countries');
      this.countries = data.items;
      if (!this.countries.some(country => country.id === this.countryId)) {
        const preferred = this.countries.find(country => country.is_default);
        this.countryId = (preferred || this.countries[0] || {}).id || null;
      }
    },
    // Ciudades: los estados del país elegido (vienen con el país).
    countryStates() {
      const country = this.countries.find(item => item.id === this.countryId);
      return country ? country.states : [];
    },
    async fetchLineGroups() {
      const { data } = await CrmCatalogs.list('lookups', {
        kind: 'line_group',
      });
      this.lineGroups = data.items;
    },
    async fetch() {
      if (this.current.panel) return;
      this.loading = true;
      try {
        const params = this.current.kind ? { kind: this.current.kind } : {};
        if (this.resource === 'states') {
          await this.fetchCountries();
          params.country_id = this.countryId;
        }
        if (this.resource === 'cities') {
          await this.fetchCountries();
          const states = this.countryStates();
          if (!states.some(state => state.id === this.stateId)) {
            this.stateId = (states[0] || {}).id || null;
          }
          // País sin estados: no hay ciudades que mostrar (sin estado no se filtra).
          if (!this.stateId) {
            this.items = [];
            return;
          }
          params.catalog = 'true';
          params.state_id = this.stateId;
        }
        if (this.resource === 'article_lines') await this.fetchLineGroups();
        if (this.resource === 'taxes' && !this.taxTypes.length) {
          const response = await CrmCatalogs.fetch();
          this.taxTypes = response.data.tax_types;
        }
        const { data } = await CrmCatalogs.list(this.resource, params);
        this.items = data.items;
      } catch (error) {
        this.items = [];
        useAlert(errorMessage(error, this.$t('CRM_ZEUS.ERROR')));
      } finally {
        this.loading = false;
      }
    },
    detail(item) {
      if (this.resource === 'sellers') return item.user_name || '';
      if (this.resource === 'currencies') {
        const rate = item.fixed_exchange_rate
          ? `${this.$t('CRM_ZEUS.CATALOGS.RATE')} ${item.fixed_exchange_rate}`
          : '';
        return [
          item.iso_code,
          item.symbol,
          item.is_local && this.$t('CRM_ZEUS.CATALOGS.LOCAL'),
          rate,
        ]
          .filter(Boolean)
          .join(' · ');
      }
      if (this.resource === 'countries') {
        return [
          item.abbreviation,
          item.iso_code,
          this.$t('CRM_ZEUS.CATALOGS.STATES_COUNT', { n: item.states.length }),
        ]
          .filter(Boolean)
          .join(' · ');
      }
      if (this.resource === 'states') return item.abbreviation || '';
      if (this.resource === 'article_lines') {
        return [item.key, item.group_name].filter(Boolean).join(' · ');
      }
      if (this.resource === 'units') return item.sat_key || '';
      if (this.isWarehouses) return item.short_name || '';
      if (this.resource === 'characteristics') {
        return (
          item.values.map(value => value.name).join(' · ') ||
          this.$t('CRM_ZEUS.CATALOGS.NO_VALUES')
        );
      }
      if (this.resource === 'taxes') {
        return `${this.$t(
          `CRM_ZEUS.TAX_TYPE.${item.tax_type.toUpperCase()}`
        )} · ${item.percent} %`;
      }
      if (this.resource === 'payment_terms') {
        return (
          item.installments
            .map(i => this.$t('CRM_ZEUS.CATALOGS.INSTALLMENT', i))
            .join(' · ') || this.$t('CRM_ZEUS.CATALOGS.CASH')
        );
      }
      return '';
    },
    openNew() {
      this.form = BLANKS[this.resource]();
      if (this.resource === 'cities') this.form.state_id = this.stateId || '';
      // Una línea nueva propone el grupo predeterminado, como el artículo propone su línea.
      if (this.resource === 'article_lines') {
        this.form.group_id = defaultId(this.lineGroups) || '';
      }
    },
    openEdit(item) {
      if (!this.isAdmin) return;
      this.form = {
        ...BLANKS[this.resource](),
        ...item,
        installments: (item.installments || []).map(i => ({ ...i })),
        values: (item.values || []).map(value => ({ ...value })),
      };
      if (this.resource === 'sellers') this.form.user_id = item.user_id || '';
      if (this.isWarehouses) this.form.wasMain = item.is_default;
      if (this.resource === 'currencies') {
        this.form.fixed_exchange_rate = item.fixed_exchange_rate || '';
      }
    },
    addInstallment() {
      this.form.installments.push({ days: 0, percent: 100 });
    },
    removeInstallment(index) {
      const item = this.form.installments[index];
      if (item.id) this.$set(item, DESTROY, true);
      else this.form.installments.splice(index, 1);
    },
    addValue() {
      this.form.values.push({ name: '', code: '' });
    },
    // Orden de captura (decisión 2026-12-01): se mueve entre los que no se van a quitar.
    moveValue(index, step) {
      const list = this.form.values;
      let target = index + step;
      while (list[target] && list[target][DESTROY]) target += step;
      if (target < 0 || target >= list.length) return;
      const [item] = list.splice(index, 1);
      list.splice(target, 0, item);
    },
    canMoveValue(index, step) {
      const others =
        step < 0
          ? this.form.values.slice(0, index)
          : this.form.values.slice(index + 1);
      return others.some(item => !item[DESTROY]);
    },
    removeValue(index) {
      const item = this.form.values[index];
      if (item.id) this.$set(item, DESTROY, true);
      else this.form.values.splice(index, 1);
    },
    payload() {
      const {
        id,
        installments,
        values,
        credit_days: _,
        user_name: __,
        states: ___,
        country_name: ____,
        group_name: ______,
        erp_id: _______,
        full_name: _________,
        wasMain: ________,
        country_id: _____,
        ...rest
      } = this.form;
      const data = { ...rest };
      if (this.resource === 'states' && !id) data.country_id = this.countryId;
      if (this.current.kind && !id) data.kind = this.current.kind;
      if (this.resource === 'sellers') data.user_id = data.user_id || null;
      if (this.resource === 'currencies') {
        data.fixed_exchange_rate = data.fixed_exchange_rate || null;
      }
      if (this.resource === 'characteristics') {
        let position = 0;
        data.values_attributes = values.map(({ erp_id: _e, ...value }) => {
          if (value[DESTROY]) return value;
          position += 1;
          return { ...value, position: position - 1 };
        });
      }
      if (this.resource === 'payment_terms') {
        data.installments_attributes = installments.map((item, position) => ({
          ...item,
          position,
        }));
      }
      return data;
    },
    async save() {
      if (!this.form.name.trim()) return;
      this.saving = true;
      try {
        const { key } = this.current;
        if (this.form.id) {
          await CrmCatalogs.updateItem(
            this.resource,
            key,
            this.form.id,
            this.payload()
          );
        } else {
          await CrmCatalogs.createItem(this.resource, key, this.payload());
        }
        useAlert(this.$t('CRM_ZEUS.CATALOGS.SAVED'));
        this.form = null;
        this.fetch();
      } catch (error) {
        useAlert(errorMessage(error, this.$t('CRM_ZEUS.ERROR')));
      } finally {
        this.saving = false;
      }
    },
    async remove() {
      if (!(await this.$refs.deleteDialog.showConfirmation())) return;
      try {
        await CrmCatalogs.deleteItem(this.resource, this.form.id);
        this.form = null;
        this.fetch();
      } catch (error) {
        useAlert(errorMessage(error, this.$t('CRM_ZEUS.ERROR')));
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
      class="flex flex-wrap items-start justify-between gap-3 pb-3"
      :class="embedded ? '' : 'px-6 pt-5'"
    >
      <div class="max-w-2xl">
        <h2
          v-if="embedded"
          class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ title || label(current) }}
        </h2>
        <h1
          v-else
          class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100"
        >
          {{ title || $t('CRM_ZEUS.CATALOGS.TITLE') }}
        </h1>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{
            isAdmin
              ? $t('CRM_ZEUS.CATALOGS.DESCRIPTION')
              : $t('CRM_ZEUS.CATALOGS.READ_ONLY')
          }}
        </p>
      </div>
      <woot-button
        v-if="isAdmin && !current.panel"
        size="small"
        icon="add"
        :is-disabled="noStatesForCities"
        @click="openNew"
      >
        {{ $t('CRM_ZEUS.CATALOGS.ADD', { item: singular(current) }) }}
      </woot-button>
    </header>

    <div class="flex flex-1 min-h-0 gap-4 pb-4" :class="embedded ? '' : 'px-6'">
      <!-- Dentro de otra pantalla con su propio menú (embedded) no va el menú de grupos. -->
      <nav
        v-if="!embedded"
        class="flex flex-col flex-shrink-0 w-56 overflow-auto"
      >
        <!-- Cada grupo con título marcado y sus opciones con sangría. -->
        <div
          v-for="(section, index) in groupedCatalogs"
          :key="section.group"
          class="pb-2"
          :class="{ 'mt-3': index > 0 }"
        >
          <p
            class="flex items-center gap-2 px-2 pb-1 m-0 text-sm font-semibold text-slate-800 dark:text-slate-100"
          >
            <fluent-icon :icon="section.icon" size="16" class="text-woot-500" />
            {{ $t(`CRM_ZEUS.CATALOGS.GROUPS.${section.group.toUpperCase()}`) }}
          </p>
          <button
            v-for="catalog in section.items"
            :key="catalog.id"
            type="button"
            class="w-full py-1.5 pl-8 pr-3 text-sm text-left rounded-md"
            :class="
              current.id === catalog.id
                ? 'bg-woot-50 text-woot-700 font-medium dark:bg-woot-800/30'
                : 'text-slate-700 hover:bg-slate-50 dark:text-slate-200 dark:hover:bg-slate-800'
            "
            @click="select(catalog)"
          >
            {{ label(catalog) }}
          </button>
        </div>
      </nav>

      <div v-if="current.panel" class="flex-1 overflow-auto">
        <component :is="current.panel" :is-admin="isAdmin" />
      </div>
      <div v-else class="flex-1 overflow-auto">
        <div
          v-if="resource === 'cities'"
          class="flex flex-wrap items-center gap-4 mb-3 text-sm"
        >
          <label class="flex items-center gap-2">
            {{ $t('CRM_ZEUS.CATALOGS.COUNTRY') }}
            <select v-model="countryId" class="!mb-0" @change="fetch">
              <option
                v-for="country in countries"
                :key="country.id"
                :value="country.id"
              >
                {{ country.name }}
              </option>
            </select>
          </label>
          <label class="flex items-center gap-2">
            {{ $t('CRM_ZEUS.CATALOGS.STATE') }}
            <select v-model="stateId" class="!mb-0" @change="fetch">
              <option
                v-for="state in countryStates()"
                :key="state.id"
                :value="state.id"
              >
                {{ state.name }}
              </option>
            </select>
          </label>
        </div>
        <label
          v-if="resource === 'states'"
          class="flex items-center max-w-sm gap-2 mb-3 text-sm"
        >
          {{ $t('CRM_ZEUS.CATALOGS.COUNTRY') }}
          <select v-model="countryId" class="!mb-0" @change="fetch">
            <option
              v-for="country in countries"
              :key="country.id"
              :value="country.id"
            >
              {{ country.name }}
            </option>
          </select>
        </label>
        <Spinner v-if="loading" />
        <p
          v-else-if="!items.length"
          class="py-12 text-sm text-center text-slate-500"
        >
          {{
            noStatesForCities
              ? $t('CRM_ZEUS.CATALOGS.NO_STATES_FOR_CITIES')
              : $t('CRM_ZEUS.CATALOGS.EMPTY')
          }}
        </p>
        <table v-else class="w-full text-sm">
          <thead>
            <tr
              class="text-left border-b text-slate-500 border-slate-50 dark:border-slate-800"
            >
              <th class="px-3 py-2 font-medium">
                {{ $t('CRM_ZEUS.CATALOGS.COLUMNS.NAME') }}
              </th>
              <th class="px-3 py-2 font-medium">
                {{ $t('CRM_ZEUS.CATALOGS.COLUMNS.DETAIL') }}
              </th>
              <th v-if="hasDefault" class="px-3 py-2 font-medium">
                {{ $t(`CRM_ZEUS.CATALOGS.COLUMNS.${defaultColumn}`) }}
              </th>
              <th v-if="hasActive" class="px-3 py-2 font-medium">
                {{ $t('CRM_ZEUS.CATALOGS.COLUMNS.ACTIVE') }}
              </th>
            </tr>
          </thead>
          <tbody class="divide-y divide-slate-50 dark:divide-slate-800">
            <tr
              v-for="item in items"
              :key="item.id"
              :class="{
                'cursor-pointer hover:bg-slate-25 dark:hover:bg-slate-800':
                  isAdmin,
                'opacity-60': hasActive && !item.active,
              }"
              @click="openEdit(item)"
            >
              <td
                class="px-3 py-2 font-medium text-slate-800 dark:text-slate-100"
              >
                {{ item.name }}
              </td>
              <td class="px-3 py-2 text-slate-600 dark:text-slate-300">
                {{ detail(item) || '—' }}
              </td>
              <td v-if="hasDefault" class="px-3 py-2">
                <fluent-icon
                  v-if="item.is_default"
                  icon="star-emphasis"
                  size="16"
                  class="text-amber-500"
                />
                <span
                  v-if="item.for_distributors"
                  class="ml-1 text-xs text-woot-600 dark:text-woot-300"
                >
                  {{ $t('CRM_ZEUS.CATALOGS.DISTRIBUTORS_BADGE') }}
                </span>
              </td>
              <td v-if="hasActive" class="px-3 py-2">
                <fluent-icon
                  v-if="item.active"
                  icon="checkmark"
                  size="16"
                  class="text-green-600"
                />
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>

    <woot-modal
      :show="!!form"
      :on-close="() => (form = null)"
      modal-type="right-aligned"
      size="wide"
    >
      <div v-if="form" class="flex flex-col h-auto">
        <woot-modal-header
          :header-title="
            $t(form.id ? 'CRM_ZEUS.CATALOGS.EDIT' : 'CRM_ZEUS.CATALOGS.ADD', {
              item: singular(current),
            })
          "
        />
        <form
          class="flex flex-col w-full gap-1 px-8 pt-4"
          @submit.prevent="save"
        >
          <label>
            {{ $t('CRM_ZEUS.CATALOGS.COLUMNS.NAME') }}
            <input
              v-model="form.name"
              type="text"
              :maxlength="nameMax"
              required
            />
          </label>

          <label v-if="resource === 'cities'">
            {{ $t('CRM_ZEUS.CATALOGS.STATE') }}
            <select v-model="form.state_id" required>
              <option
                v-for="state in countryStates()"
                :key="state.id"
                :value="state.id"
              >
                {{ state.name }}
              </option>
            </select>
          </label>

          <div
            v-if="resource === 'article_lines'"
            class="grid grid-cols-1 gap-x-4 sm:grid-cols-[1fr_2fr]"
          >
            <label>
              {{ $t('CRM_ZEUS.CATALOGS.LINE_KEY') }}
              <input v-model="form.key" type="text" maxlength="20" />
            </label>
            <label>
              {{ $t('CRM_ZEUS.CATALOGS.LINE_GROUP') }}
              <select v-model="form.group_id">
                <option value="">—</option>
                <option
                  v-for="group in lineGroups"
                  :key="group.id"
                  :value="group.id"
                >
                  {{ group.name }}
                </option>
              </select>
            </label>
          </div>

          <label v-if="isWarehouses">
            {{ $t('CRM_ZEUS.CATALOGS.SHORT_NAME') }}
            <input
              v-model="form.short_name"
              type="text"
              maxlength="30"
              required
            />
          </label>

          <template v-if="resource === 'characteristics'">
            <p
              class="mt-2 mb-1 text-sm font-medium text-slate-800 dark:text-slate-100"
            >
              {{ $t('CRM_ZEUS.CATALOGS.VALUES') }}
            </p>
            <p class="mt-0 mb-2 text-xs text-slate-500">
              {{ $t('CRM_ZEUS.CATALOGS.VALUES_HINT') }}
            </p>
            <template v-for="(item, index) in form.values">
              <div
                v-if="!item._destroy"
                :key="item.id || `new-${index}`"
                class="flex items-center gap-2 mb-2"
              >
                <input
                  v-model="item.name"
                  type="text"
                  maxlength="20"
                  required
                  :placeholder="$t('CRM_ZEUS.CATALOGS.VALUE_NAME')"
                  class="!mb-0 flex-1"
                />
                <input
                  v-model="item.code"
                  type="text"
                  maxlength="3"
                  :placeholder="$t('CRM_ZEUS.CATALOGS.VALUE_CODE')"
                  class="!mb-0 !w-24"
                />
                <woot-button
                  type="button"
                  size="tiny"
                  variant="clear"
                  color-scheme="secondary"
                  icon="chevron-up"
                  :disabled="!canMoveValue(index, -1)"
                  :title="$t('CRM_ZEUS.CATALOGS.MOVE_UP')"
                  @click="moveValue(index, -1)"
                />
                <woot-button
                  type="button"
                  size="tiny"
                  variant="clear"
                  color-scheme="secondary"
                  icon="chevron-down"
                  :disabled="!canMoveValue(index, 1)"
                  :title="$t('CRM_ZEUS.CATALOGS.MOVE_DOWN')"
                  @click="moveValue(index, 1)"
                />
                <woot-button
                  type="button"
                  size="tiny"
                  variant="clear"
                  color-scheme="alert"
                  icon="dismiss"
                  @click="removeValue(index)"
                />
              </div>
            </template>
            <div>
              <woot-button
                type="button"
                size="small"
                variant="smooth"
                color-scheme="secondary"
                icon="add"
                @click="addValue"
              >
                {{ $t('CRM_ZEUS.CATALOGS.ADD_VALUE') }}
              </woot-button>
            </div>
          </template>

          <label v-if="resource === 'units'">
            {{ $t('CRM_ZEUS.CATALOGS.SAT_UNIT_KEY') }}
            <input
              v-model="form.sat_key"
              type="text"
              maxlength="3"
              :placeholder="$t('CRM_ZEUS.CATALOGS.SAT_UNIT_PLACEHOLDER')"
            />
            <span class="text-xs text-slate-500 dark:text-slate-400">
              {{ $t('CRM_ZEUS.CATALOGS.SAT_UNIT_HINT') }}
            </span>
          </label>

          <div
            v-if="resource === 'taxes'"
            class="grid grid-cols-1 gap-x-4 sm:grid-cols-[2fr_1fr]"
          >
            <label>
              {{ $t('CRM_ZEUS.CATALOGS.TAX_TYPE') }}
              <select v-model="form.tax_type">
                <option v-for="type in taxTypes" :key="type" :value="type">
                  {{ $t(`CRM_ZEUS.TAX_TYPE.${type.toUpperCase()}`) }}
                </option>
              </select>
            </label>
            <label>
              {{ $t('CRM_ZEUS.CATALOGS.TAX_PERCENT') }}
              <input
                v-model.number="form.percent"
                type="number"
                min="0"
                max="100"
                step="0.000001"
              />
            </label>
          </div>

          <div v-if="isGeo" class="grid grid-cols-1 gap-x-4 sm:grid-cols-2">
            <label>
              {{ $t('CRM_ZEUS.CATALOGS.ABBREVIATION') }}
              <input
                v-model="form.abbreviation"
                type="text"
                maxlength="10"
                :placeholder="
                  resource === 'states'
                    ? $t('CRM_ZEUS.CATALOGS.STATE_ABBR_PLACEHOLDER')
                    : $t('CRM_ZEUS.CATALOGS.COUNTRY_ABBR_PLACEHOLDER')
                "
              />
            </label>
            <label v-if="resource === 'countries'">
              {{ $t('CRM_ZEUS.CATALOGS.ISO_CODE') }}
              <input
                v-model="form.iso_code"
                type="text"
                maxlength="3"
                :placeholder="$t('CRM_ZEUS.CATALOGS.COUNTRY_ISO_PLACEHOLDER')"
              />
            </label>
          </div>
          <p
            v-if="resource === 'states'"
            class="mt-0 text-xs text-slate-500 dark:text-slate-400"
          >
            {{ $t('CRM_ZEUS.CATALOGS.STATE_HINT') }}
          </p>

          <template v-if="resource === 'sellers'">
            <label>
              {{ $t('CRM_ZEUS.CATALOGS.SELLER_USER') }}
              <select v-model="form.user_id">
                <option value="">{{ $t('CRM_ZEUS.CATALOGS.NO_USER') }}</option>
                <option
                  v-for="agent in agents"
                  :key="agent.id"
                  :value="agent.id"
                >
                  {{ agent.name }}
                </option>
              </select>
            </label>
            <label>
              {{ $t('CRM_ZEUS.CATALOGS.NOTES') }}
              <textarea v-model="form.notes" rows="3" />
            </label>
          </template>

          <template v-if="resource === 'currencies'">
            <div class="grid grid-cols-1 gap-x-4 sm:grid-cols-3">
              <label>
                {{ $t('CRM_ZEUS.CATALOGS.ISO_CODE') }}
                <input
                  v-model="form.iso_code"
                  type="text"
                  maxlength="3"
                  :placeholder="$t('CRM_ZEUS.CATALOGS.ISO_PLACEHOLDER')"
                />
              </label>
              <label>
                {{ $t('CRM_ZEUS.CATALOGS.SYMBOL') }}
                <input v-model="form.symbol" type="text" maxlength="10" />
              </label>
              <label>
                {{ $t('CRM_ZEUS.CATALOGS.FIXED_RATE') }}
                <input
                  v-model="form.fixed_exchange_rate"
                  type="number"
                  min="0"
                  step="0.0001"
                  :disabled="form.is_local"
                />
              </label>
            </div>
            <label>
              {{ $t('CRM_ZEUS.CATALOGS.AMOUNT_IN_WORDS') }}
              <input
                v-model="form.amount_in_words"
                type="text"
                maxlength="50"
                :placeholder="
                  $t('CRM_ZEUS.CATALOGS.AMOUNT_IN_WORDS_PLACEHOLDER')
                "
              />
              <span class="text-xs text-slate-500 dark:text-slate-400">
                {{ $t('CRM_ZEUS.CATALOGS.AMOUNT_IN_WORDS_HINT') }}
              </span>
            </label>
            <label class="flex items-center gap-2">
              <input v-model="form.is_local" type="checkbox" class="!m-0" />
              {{ $t('CRM_ZEUS.CATALOGS.IS_LOCAL') }}
            </label>
          </template>

          <template v-if="resource === 'payment_terms'">
            <div class="grid grid-cols-1 gap-x-4 sm:grid-cols-2">
              <label>
                {{ $t('CRM_ZEUS.CATALOGS.EARLY_DISCOUNT') }}
                <input
                  v-model.number="form.early_payment_discount_percent"
                  type="number"
                  min="0"
                  max="100"
                  step="0.01"
                />
              </label>
              <label>
                {{ $t('CRM_ZEUS.CATALOGS.EARLY_DAYS') }}
                <input
                  v-model.number="form.early_payment_days"
                  type="number"
                  min="0"
                />
              </label>
            </div>
            <p
              class="mt-2 mb-1 text-sm font-medium text-slate-800 dark:text-slate-100"
            >
              {{ $t('CRM_ZEUS.CATALOGS.INSTALLMENTS') }}
            </p>
            <p class="mt-0 mb-2 text-xs text-slate-500">
              {{ $t('CRM_ZEUS.CATALOGS.INSTALLMENTS_HINT') }}
            </p>
            <template v-for="(item, index) in form.installments">
              <div
                v-if="!item._destroy"
                :key="item.id || `new-${index}`"
                class="flex items-center gap-2 mb-2"
              >
                <input
                  v-model.number="item.days"
                  type="number"
                  min="0"
                  class="!mb-0 !w-24"
                />
                <span class="text-sm text-slate-600">{{
                  $t('CRM_ZEUS.CATALOGS.DAYS')
                }}</span>
                <input
                  v-model.number="item.percent"
                  type="number"
                  min="0"
                  max="100"
                  step="0.01"
                  class="!mb-0 !w-24"
                />
                <span class="text-sm text-slate-600">%</span>
                <woot-button
                  type="button"
                  size="tiny"
                  variant="clear"
                  color-scheme="alert"
                  icon="dismiss"
                  @click="removeInstallment(index)"
                />
              </div>
            </template>
            <div class="flex items-center gap-3">
              <woot-button
                type="button"
                size="small"
                variant="smooth"
                color-scheme="secondary"
                icon="add"
                @click="addInstallment"
              >
                {{ $t('CRM_ZEUS.CATALOGS.ADD_INSTALLMENT') }}
              </woot-button>
              <span
                v-if="form.installments.some(i => !i._destroy)"
                class="text-sm"
                :class="
                  installmentsTotal === 100 ? 'text-green-700' : 'text-red-600'
                "
              >
                {{
                  $t('CRM_ZEUS.CATALOGS.TOTAL', { total: installmentsTotal })
                }}
              </span>
            </div>
          </template>

          <label v-if="hasDefault" class="flex items-center gap-2 mt-3">
            <input
              v-model="form.is_default"
              type="checkbox"
              class="!m-0"
              :disabled="lockedMain"
            />
            {{
              $t(
                isWarehouses
                  ? 'CRM_ZEUS.CATALOGS.IS_MAIN'
                  : 'CRM_ZEUS.CATALOGS.IS_DEFAULT'
              )
            }}
          </label>
          <!-- Rol «Distribuidor» (2026-12-03): la lista con la que cotizan los distribuidores -->
          <label
            v-if="current.kind === 'price_list'"
            class="flex items-center gap-2 mt-2"
          >
            <input
              v-model="form.for_distributors"
              type="checkbox"
              class="!m-0"
              data-test="price-list-for-distributors"
            />
            {{ $t('CRM_ZEUS.CATALOGS.FOR_DISTRIBUTORS') }}
          </label>
          <p
            v-if="isWarehouses"
            class="mt-0 text-xs text-slate-500 dark:text-slate-400"
          >
            {{ $t('CRM_ZEUS.CATALOGS.MAIN_HINT') }}
          </p>
          <label v-if="hasActive" class="flex items-center gap-2">
            <input
              v-model="form.active"
              type="checkbox"
              class="!m-0"
              :disabled="isWarehouses && form.is_default"
            />
            {{ $t('CRM_ZEUS.CATALOGS.ACTIVE') }}
          </label>

          <div
            class="sticky bottom-0 z-10 flex justify-between gap-2 px-8 py-3 mt-4 -mx-8 bg-white border-t dark:bg-slate-800 border-slate-50 dark:border-slate-700"
          >
            <woot-button
              v-if="form.id && !lockedMain"
              type="button"
              variant="clear"
              color-scheme="alert"
              icon="delete"
              @click="remove"
            >
              {{ $t('CRM_ZEUS.DELETE') }}
            </woot-button>
            <span v-else />
            <div class="flex gap-2">
              <button type="button" class="button clear" @click="form = null">
                {{ $t('CRM_ZEUS.CANCEL') }}
              </button>
              <woot-submit-button
                :loading="saving"
                :button-text="$t('CRM_ZEUS.SAVE')"
              />
            </div>
          </div>
        </form>
      </div>
    </woot-modal>

    <woot-confirm-modal
      ref="deleteDialog"
      :title="$t('CRM_ZEUS.CATALOGS.DELETE_TITLE', { item: singular(current) })"
      :description="deleteDescription"
      :confirm-label="$t('CRM_ZEUS.DELETE')"
      :cancel-label="$t('CRM_ZEUS.CANCEL')"
    />
  </div>
</template>
