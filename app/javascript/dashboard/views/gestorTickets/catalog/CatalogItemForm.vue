<!--
  Plan-Catalogo-Cotizaciones C1 — alta y edición de un producto, servicio o
  refacción (panel lateral, mismo estilo que el formulario de contacto).
  Categoría, unidad e impuesto se eligen de las listas de «Parámetros» (params); se ofrecen las activas y la
  que ya tenga el producto aunque esté desactivada.
  Migración CRM Zeus: en pestañas — General (estatus, notas, por catalogar) · Precios e impuestos (impuestos adicionales
  y precio por lista) · Compra y peso · Kit (sus componentes).
-->
<script>
import { useAlert } from 'dashboard/composables';
import CatalogItemsAPI from 'dashboard/api/catalogItems';
import CatalogPicker from './CatalogPicker.vue';

const STATUSES = [
  'active',
  'purchases_suspended',
  'sales_suspended',
  'suspended',
  'inactive',
];
const TABS = ['GENERAL', 'TAXES', 'PURCHASE', 'KIT'];
// Lo que llega del servidor y no se manda de regreso (se calcula allá o va por su lado).
const READ_ONLY = [
  'category',
  'unit',
  'active',
  'image_url',
  'status_label',
  'sellable',
  'catalog_status',
  'extra_taxes',
  'tax_name',
  'tax_percent',
  'quote_price',
  'withholdings',
];

export default {
  name: 'CatalogItemForm',
  components: { CatalogPicker },
  props: {
    show: { type: Boolean, default: false },
    item: { type: Object, default: null },
    params: {
      type: Object,
      default: () => ({ categories: [], taxes: [], units: [] }),
    },
    defaultCurrency: { type: String, default: 'MXN' },
    showCost: { type: Boolean, default: true },
  },
  emits: ['close', 'saved', 'goPriceLists'],
  data() {
    // image: la foto que eligió (se sube al guardar); dropImage: quitar la que tenía.
    return {
      form: this.blank(),
      saving: false,
      image: null,
      dropImage: false,
      tab: 'GENERAL',
    };
  },
  computed: {
    isEdit() {
      return !!(this.item && this.item.id);
    },
    statuses() {
      return STATUSES;
    },
    tabs() {
      return TABS;
    },
    uncatalogued() {
      return this.isEdit && this.item.catalog_status === 'uncatalogued';
    },
    // Como CRM Zeus: un renglón por precio (lista · precio · moneda); un precio por lista.
    priceLists() {
      return (this.params.price_lists || []).filter(
        list => list.active || this.usedPriceLists.includes(list.id)
      );
    },
    // La lista predeterminada: su precio y moneda son los del producto (como CRM Zeus).
    defaultListId() {
      const list = (this.params.price_lists || []).find(
        row => row.is_default && row.active
      );
      return list ? list.id : null;
    },
    defaultRow() {
      return this.form.prices.find(row => this.isDefaultRow(row)) || null;
    },
    defaultPrice() {
      return this.defaultRow ? this.defaultRow.price : '';
    },
    usedPriceLists() {
      return this.form.prices.map(row => row.price_list_id);
    },
    allListsUsed() {
      return this.priceLists.every(list =>
        this.usedPriceLists.includes(list.id)
      );
    },
    // Monedas del catálogo con clave ISO: las activas y la que ya tiene el producto.
    currencyOptions() {
      return (this.params.currencies || []).filter(
        row => row.iso_code && (row.active || row.id === this.form.currency_id)
      );
    },
    // Impuestos adicionales: los trasladados que no son el principal (activos o ya elegidos).
    extraTaxOptions() {
      const chosen = this.form.extra_tax_rate_ids || [];
      return (this.params.taxes || []).filter(
        row =>
          row.kind !== 'withholding' &&
          row.id !== this.form.tax_rate_id &&
          (row.active || chosen.includes(row.id))
      );
    },
    categoryOptions() {
      return (this.params.categories || []).flatMap(category =>
        [
          category,
          ...(category.children || []).map(child => ({
            ...child,
            label: `\u00a0\u00a0· ${child.name}`,
          })),
        ].filter(row => this.offered(row, this.form.catalog_category_id))
      );
    },
    unitOptions() {
      return (this.params.units || []).filter(row =>
        this.offered(row, this.form.catalog_unit_id)
      );
    },
    taxOptions() {
      return (this.params.taxes || []).filter(
        row =>
          row.kind !== 'withholding' && this.offered(row, this.form.tax_rate_id)
      );
    },
    // Retenciones: las activas y las que ya lleva el producto.
    withholdingOptions() {
      const chosen = this.form.withholding_rate_ids || [];
      return (this.params.taxes || []).filter(
        row =>
          row.kind === 'withholding' && (row.active || chosen.includes(row.id))
      );
    },
    defaultTax() {
      return (this.params.taxes || []).find(
        tax => tax.is_default && tax.kind !== 'withholding'
      );
    },
    manageable() {
      return !!this.params.can_edit;
    },
  },
  watch: {
    show: {
      immediate: true,
      handler(open) {
        if (!open) return;
        this.form = this.item ? this.fromItem(this.item) : this.blank();
        this.image = null;
        this.dropImage = false;
        this.tab = 'GENERAL';
      },
    },
  },
  methods: {
    fromItem(item) {
      return {
        ...this.blank(),
        ...item,
        prices: this.withDefaultRow(item),
        extra_tax_rate_ids: item.extra_tax_rate_ids || [],
        components: (item.components || []).map(row => ({
          component_id: row.catalog_item_id,
          name: row.name,
          sku: row.sku,
          unit: row.unit,
          quantity: row.per_kit,
          replaceable: !!row.replaceable,
          units_editable: !!row.units_editable,
        })),
      };
    },
    defaultCurrencyId() {
      const list = (this.params && this.params.currencies) || [];
      const usable = list.filter(row => row.active && row.iso_code);
      const byCode = usable.find(row => row.iso_code === this.defaultCurrency);
      const chosen = usable.find(row => row.is_default) || byCode || usable[0];
      return chosen ? chosen.id : null;
    },
    addComponent(product) {
      if (product.is_kit) {
        useAlert(this.$t('CATALOG.ZEUS.COMPONENT_IS_KIT'));
        return;
      }
      if (
        product.id === this.item?.id ||
        this.form.components.some(row => row.component_id === product.id)
      )
        return;
      this.form.components.push({
        component_id: product.id,
        name: product.name,
        sku: product.sku,
        unit: product.unit,
        quantity: 1,
        replaceable: false,
        units_editable: false,
      });
    },
    removeComponent(index) {
      this.form.components.splice(index, 1);
    },
    async catalogIt() {
      try {
        const { data } = await CatalogItemsAPI.catalog(this.item.id);
        useAlert(this.$t('CATALOG.ZEUS.CATALOGUED'));
        this.$emit('saved', data.catalog_item);
      } catch {
        useAlert(this.$t('CATALOG.ERROR'));
      }
    },
    payloadOf(form) {
      const payload = { ...form };
      READ_ONLY.forEach(key => delete payload[key]);
      delete payload.kind; // lo pone el servidor según «Inventariable»
      if (!this.showCost) delete payload.cost;
      payload.components = form.is_kit
        ? form.components.map(row => ({
            component_id: row.component_id,
            quantity: row.quantity,
            replaceable: row.replaceable,
            units_editable: row.units_editable,
          }))
        : [];
      const main = form.prices.find(row => this.isDefaultRow(row));
      if (main) {
        payload.price = main.price;
        payload.currency_id = main.currency_id;
      }
      payload.prices = form.prices
        .filter(
          row => row.price_list_id && row.price !== '' && row.price != null
        )
        .map(row => ({
          price_list_id: row.price_list_id,
          price: row.price,
          currency_id: row.currency_id || null,
        }));
      delete payload.currency; // el código lo pone el servidor con la moneda elegida
      return payload;
    },
    isDefaultRow(row) {
      return !!this.defaultListId && row.price_list_id === this.defaultListId;
    },
    // Al dar de alta: el renglón de la lista predeterminada con la moneda predeterminada.
    defaultPriceRows(price = '', currencyId = this.defaultCurrencyId()) {
      const list = (this.params.price_lists || []).find(
        row => row.is_default && row.active
      );
      return list
        ? [{ price_list_id: list.id, price, currency_id: currencyId }]
        : [];
    },
    // Al editar: la predeterminada primero, con la moneda del producto (si no tenía renglón, con su precio).
    withDefaultRow(item) {
      const rows = (item.prices || []).map(row => ({
        price_list_id: row.price_list_id,
        price: row.price,
        currency_id: row.currency_id || null,
      }));
      const fallback = this.defaultPriceRows(item.price, item.currency_id);
      const index = rows.findIndex(row => this.isDefaultRow(row));
      if (index < 0) return [...fallback, ...rows];
      const [main] = rows.splice(index, 1);
      return [
        { ...main, currency_id: main.currency_id || item.currency_id },
        ...rows,
      ];
    },
    addPrice() {
      const free = this.priceLists.find(
        list => !this.usedPriceLists.includes(list.id)
      );
      this.form.prices.push({
        price_list_id: free ? free.id : '',
        price: '',
        currency_id: null,
      });
    },
    removePrice(index) {
      this.form.prices.splice(index, 1);
    },
    pickImage(event) {
      const [file] = event.target.files || [];
      this.image = file || null;
      this.dropImage = false;
    },
    // La foto va aparte del producto (multipart): después de guardarlo.
    async saveImage(item) {
      if (this.image) {
        const { data } = await CatalogItemsAPI.uploadImage(item.id, this.image);
        return data.catalog_item;
      }
      if (this.dropImage && item.image_url) {
        const { data } = await CatalogItemsAPI.removeImage(item.id);
        return data.catalog_item;
      }
      return item;
    },
    blank() {
      return {
        name: '',
        sku: '',
        catalog_category_id: null,
        catalog_unit_id: null,
        tax_rate_id: null,
        price_includes_tax: false,
        variable_price: false, // Precio variable (Quotes::PriceGuard)
        sat_code: '',
        withholding_rate_ids: [],
        price: '',
        currency: this.defaultCurrency,
        // Migración CRM Zeus: la moneda del catálogo de monedas (la predeterminada al crear).
        currency_id: this.defaultCurrencyId(),
        cost: '',
        duration_minutes: '',
        description: '',
        status: 'active',
        suspended_on: '',
        suspension_reason: '',
        notes: '',
        extra_tax_rate_ids: [],
        // Al dar de alta se propone la lista predeterminada (como CRM Zeus).
        prices: this.defaultPriceRows(),
        // Inventariable sustituye a «Tipo»: marcado = producto, sin marcar = servicio (el servidor pone el tipo).
        is_stockable: false,
        purchase_unit: '',
        purchase_unit_content: 1,
        unit_weight: 0,
        is_kit: false,
        components: [],
      };
    },
    // Las activas y la que ya tiene el producto.
    offered(row, currentId) {
      return row.active || row.id === currentId;
    },
    async save() {
      if (!this.form.name.trim()) return;
      if (this.defaultRow && `${this.defaultRow.price ?? ''}` === '') {
        this.tab = 'GENERAL';
        useAlert(this.$t('CATALOG.ZEUS.DEFAULT_PRICE_REQUIRED'));
        return;
      }
      this.saving = true;
      // La categoría y la unidad van por su lista (el texto lo arma el servidor).
      const payload = this.payloadOf(this.form);
      try {
        const { data } = this.isEdit
          ? await CatalogItemsAPI.update(this.item.id, {
              catalog_item: payload,
            })
          : await CatalogItemsAPI.create({ catalog_item: payload });
        const saved = await this.saveImage(data.catalog_item);
        useAlert(this.$t('CATALOG.SAVED'));
        this.$emit('saved', saved);
      } catch (error) {
        const message = error?.response?.data?.error;
        useAlert(
          Array.isArray(message) ? message.join(', ') : this.$t('CATALOG.ERROR')
        );
      } finally {
        this.saving = false;
      }
    },
  },
};
</script>

<template>
  <woot-modal
    :show="show"
    :on-close="() => $emit('close')"
    modal-type="right-aligned"
    size="wide"
  >
    <div class="flex flex-col h-auto">
      <woot-modal-header
        :header-title="
          isEdit ? $t('CATALOG.FORM.EDIT_TITLE') : $t('CATALOG.FORM.NEW_TITLE')
        "
      />
      <form
        class="flex flex-col self-stretch w-full gap-1 px-8 pt-4 pb-0"
        @submit.prevent="save"
      >
        <div
          v-if="uncatalogued"
          class="flex items-center justify-between gap-3 p-3 mb-3 text-sm rounded-md bg-amber-50 dark:bg-amber-900/30 text-amber-800 dark:text-amber-200"
        >
          <span>
            <strong>{{ $t('CATALOG.ZEUS.UNCATALOGUED') }}.</strong>
            {{ $t('CATALOG.ZEUS.UNCATALOGUED_HINT') }}
          </span>
          <woot-button size="small" @click.prevent="catalogIt">
            {{ $t('CATALOG.ZEUS.CATALOG_ACTION') }}
          </woot-button>
        </div>
        <nav
          class="flex gap-1 mb-4 border-b border-slate-100 dark:border-slate-700"
        >
          <button
            v-for="key in tabs"
            :key="key"
            type="button"
            class="px-3 py-2 -mb-px text-sm border-b-2"
            :class="
              tab === key
                ? 'border-woot-500 text-woot-600 font-medium'
                : 'border-transparent text-slate-500 hover:text-slate-700'
            "
            @click="tab = key"
          >
            {{ $t(`CATALOG.ZEUS.FORM_TABS.${key}`) }}
          </button>
        </nav>
        <div v-show="tab === 'GENERAL'">
          <div class="grid grid-cols-1 gap-x-4 sm:grid-cols-[2fr_1fr]">
            <label>
              {{ $t('CATALOG.FORM.NAME') }}
              <input v-model="form.name" type="text" required />
            </label>
            <label>
              {{ $t('CATALOG.FORM.SKU') }}
              <input v-model="form.sku" type="text" />
            </label>
          </div>
          <label>
            {{ $t('CATALOG.FORM.DESCRIPTION') }}
            <textarea v-model="form.description" rows="3" />
          </label>
          <!-- Inventariable y, si es servicio, su duración en el mismo renglón -->
          <div class="flex flex-wrap items-start gap-x-6 gap-y-2 mb-4">
            <label class="flex items-start flex-1 min-w-0 gap-2 mb-0">
              <input
                v-model="form.is_stockable"
                type="checkbox"
                class="m-0 mt-1"
              />
              <span>
                {{ $t('CATALOG.ZEUS.IS_STOCKABLE') }}
                <span class="block text-xs text-slate-500 dark:text-slate-400">
                  {{ $t('CATALOG.ZEUS.IS_STOCKABLE_HINT') }}
                </span>
              </span>
            </label>
            <label
              v-if="!form.is_stockable"
              v-tooltip="$t('CATALOG.FORM.DURATION_HINT')"
              class="flex items-center flex-shrink-0 gap-2 mb-0"
            >
              {{ $t('CATALOG.FORM.DURATION_SHORT') }}
              <input
                v-model="form.duration_minutes"
                type="number"
                min="5"
                max="720"
                step="5"
                class="!mb-0 !w-20"
              />
            </label>
          </div>
          <div class="grid grid-cols-1 gap-x-4 sm:grid-cols-2">
            <label>
              {{ $t('CATALOG.FORM.UNIT') }}
              <select v-model="form.catalog_unit_id">
                <option :value="null">
                  {{ $t('CATALOG.FORM_EXTRA.UNIT_NONE') }}
                </option>
                <option
                  v-for="option in unitOptions"
                  :key="option.id"
                  :value="option.id"
                >
                  {{ option.name }} ({{ option.abbreviation }})
                </option>
              </select>
            </label>
            <label>
              {{ $t('CATALOG.FORM.CATEGORY') }}
              <select v-model="form.catalog_category_id">
                <option :value="null">
                  {{ $t('CATALOG.FORM_EXTRA.CATEGORY_NONE') }}
                </option>
                <option
                  v-for="option in categoryOptions"
                  :key="option.id"
                  :value="option.id"
                >
                  {{ option.label || option.name }}
                </option>
              </select>
            </label>
          </div>
          <p v-if="manageable" class="mb-2 -mt-2 text-xs text-slate-500">
            {{ $t('CATALOG.FORM_EXTRA.MANAGE') }}
          </p>
          <div class="flex flex-col gap-1 mb-4">
            <span>{{ $t('CATALOG.ZEUS.PRICE_LISTS') }}</span>
            <p
              v-if="!form.prices.length"
              class="mb-0 text-xs text-slate-500 dark:text-slate-400"
            >
              {{ $t('CATALOG.ZEUS.NO_PRICES') }}
            </p>
            <div
              v-for="(row, index) in form.prices"
              :key="index"
              class="grid items-center grid-cols-[2fr_1fr_6rem_auto] gap-2"
            >
              <select
                v-model="row.price_list_id"
                class="!mb-0"
                :disabled="isDefaultRow(row)"
              >
                <option value="" disabled>
                  {{ $t('CATALOG.ZEUS.PICK_LIST') }}
                </option>
                <option
                  v-for="list in priceLists"
                  :key="list.id"
                  :value="list.id"
                  :disabled="
                    list.id !== row.price_list_id &&
                    usedPriceLists.includes(list.id)
                  "
                >
                  {{ list.name }}
                </option>
              </select>
              <input
                v-model="row.price"
                type="number"
                min="0"
                step="0.01"
                class="!mb-0 text-right"
                :placeholder="isDefaultRow(row) ? '' : defaultPrice"
              />
              <select
                v-model="row.currency_id"
                v-tooltip="$t('CATALOG.ZEUS.PRICE_CURRENCY')"
                class="!mb-0"
              >
                <option v-if="!isDefaultRow(row)" :value="null">
                  {{ $t('CATALOG.ZEUS.PRICE_CURRENCY_SAME') }}
                </option>
                <option
                  v-for="option in currencyOptions"
                  :key="option.id"
                  :value="option.id"
                >
                  {{ option.iso_code }}
                </option>
              </select>
              <woot-button
                v-if="!isDefaultRow(row)"
                type="button"
                size="tiny"
                variant="clear"
                color-scheme="alert"
                icon="dismiss"
                :title="$t('CATALOG.ZEUS.REMOVE_PRICE')"
                @click="removePrice(index)"
              />
              <span v-else class="w-6" />
            </div>
            <div class="flex flex-wrap items-center gap-3 mt-1">
              <woot-button
                type="button"
                size="small"
                variant="smooth"
                color-scheme="secondary"
                icon="add"
                :disabled="allListsUsed"
                @click="addPrice"
              >
                {{ $t('CATALOG.ZEUS.ADD_PRICE') }}
              </woot-button>
              <span
                v-if="allListsUsed"
                class="text-xs text-slate-500 dark:text-slate-400"
              >
                {{
                  priceLists.length
                    ? $t('CATALOG.ZEUS.ALL_LISTS_USED')
                    : $t('CATALOG.ZEUS.PRICE_LISTS_NONE')
                }}
                <button
                  type="button"
                  class="p-0 text-woot-600 hover:underline"
                  @click="$emit('goPriceLists')"
                >
                  {{ $t('CATALOG.ZEUS.GO_TO_LISTS') }}
                </button>
              </span>
            </div>
            <span class="text-xs text-slate-500 dark:text-slate-400">
              {{ $t('CATALOG.ZEUS.PRICE_LISTS_HINT') }}
            </span>
          </div>
          <label class="flex items-start gap-2 mb-4">
            <input
              v-model="form.price_includes_tax"
              type="checkbox"
              class="m-0 mt-1"
            />
            <span>
              {{ $t('CATALOG.FORM_EXTRA.PRICE_INCLUDES_TAX') }}
              <span class="block text-xs text-slate-500 dark:text-slate-400">
                {{ $t('CATALOG.FORM_EXTRA.PRICE_INCLUDES_TAX_HINT') }}
              </span>
            </span>
          </label>
          <label class="flex items-start gap-2 mb-4">
            <input
              v-model="form.variable_price"
              type="checkbox"
              class="m-0 mt-1"
              data-test="catalog-variable-price"
            />
            <span>
              {{ $t('CATALOG.FORM_EXTRA.VARIABLE_PRICE') }}
              <span class="block text-xs text-slate-500 dark:text-slate-400">
                {{ $t('CATALOG.FORM_EXTRA.VARIABLE_PRICE_HINT') }}
              </span>
            </span>
          </label>
          <div class="flex flex-col gap-1">
            <span>{{ $t('CATALOG.FORM.IMAGE') }}</span>
            <div
              v-if="form.image_url && !dropImage && !image"
              class="flex items-center gap-3"
            >
              <img
                :src="form.image_url"
                :alt="form.name"
                class="object-cover w-16 h-16 rounded"
              />
              <button
                type="button"
                class="text-xs text-red-600 hover:underline"
                @click="dropImage = true"
              >
                {{ $t('CATALOG.FORM.IMAGE_REMOVE') }}
              </button>
            </div>
            <input
              type="file"
              accept="image/png,image/jpeg,image/webp"
              class="!mb-0"
              @change="pickImage"
            />
            <span class="text-xs text-slate-500 dark:text-slate-400">{{
              $t('CATALOG.FORM.IMAGE_HINT')
            }}</span>
          </div>
          <div class="grid grid-cols-1 gap-x-4 sm:grid-cols-3">
            <label>
              {{ $t('CATALOG.ZEUS.STATUS') }}
              <select v-model="form.status">
                <option v-for="key in statuses" :key="key" :value="key">
                  {{ $t(`CATALOG.ZEUS.STATUSES.${key}`) }}
                </option>
              </select>
            </label>
            <template v-if="form.status !== 'active'">
              <label>
                {{ $t('CATALOG.ZEUS.SUSPENDED_ON') }}
                <input v-model="form.suspended_on" type="date" />
              </label>
              <label>
                {{ $t('CATALOG.ZEUS.SUSPENSION_REASON') }}
                <input
                  v-model="form.suspension_reason"
                  type="text"
                  maxlength="250"
                />
              </label>
            </template>
          </div>
          <p class="mb-3 -mt-2 text-xs text-slate-500">
            {{ $t('CATALOG.ZEUS.STATUS_HINT') }}
          </p>
          <label>
            {{ $t('CATALOG.ZEUS.NOTES') }}
            <textarea v-model="form.notes" rows="2" />
            <span class="text-xs text-slate-500 dark:text-slate-400">{{
              $t('CATALOG.ZEUS.NOTES_HINT')
            }}</span>
          </label>
        </div>
        <div v-show="tab === 'TAXES'">
          <div class="grid grid-cols-1 gap-x-4 sm:grid-cols-3">
            <label>
              {{ $t('CATALOG.FORM_EXTRA.TAX') }}
              <select v-model="form.tax_rate_id">
                <option :value="null">
                  {{
                    $t('CATALOG.FORM_EXTRA.TAX_DEFAULT', {
                      name: defaultTax ? defaultTax.name : '—',
                    })
                  }}
                </option>
                <option
                  v-for="option in taxOptions"
                  :key="option.id"
                  :value="option.id"
                >
                  {{ option.name }}
                </option>
              </select>
            </label>
          </div>
          <div v-if="extraTaxOptions.length" class="flex flex-col gap-1 mb-4">
            <span>{{ $t('CATALOG.ZEUS.EXTRA_TAXES') }}</span>
            <div class="flex flex-wrap gap-x-4 gap-y-1">
              <label
                v-for="option in extraTaxOptions"
                :key="option.id"
                class="flex items-center gap-1 mb-0 text-sm"
              >
                <input
                  v-model="form.extra_tax_rate_ids"
                  type="checkbox"
                  class="m-0"
                  :value="option.id"
                />
                {{ option.name }}
              </label>
            </div>
            <span class="text-xs text-slate-500 dark:text-slate-400">
              {{ $t('CATALOG.ZEUS.EXTRA_TAXES_HINT') }}
            </span>
          </div>
          <div
            v-if="withholdingOptions.length"
            class="flex flex-col gap-1 mb-4"
          >
            <span>{{ $t('CATALOG.FORM_EXTRA.WITHHOLDINGS') }}</span>
            <div class="flex flex-wrap gap-x-4 gap-y-1">
              <label
                v-for="option in withholdingOptions"
                :key="option.id"
                class="flex items-center gap-1 mb-0 text-sm"
              >
                <input
                  v-model="form.withholding_rate_ids"
                  type="checkbox"
                  class="m-0"
                  :value="option.id"
                />
                {{ option.name }}
              </label>
            </div>
            <span class="text-xs text-slate-500 dark:text-slate-400">
              {{ $t('CATALOG.FORM_EXTRA.WITHHOLDINGS_HINT') }}
            </span>
          </div>
          <label>
            {{ $t('CATALOG.FORM_EXTRA.SAT_CODE') }}
            <input
              v-model="form.sat_code"
              type="text"
              maxlength="20"
              class="uppercase"
            />
            <span class="text-xs text-slate-500 dark:text-slate-400">{{
              $t('CATALOG.FORM_EXTRA.SAT_CODE_HINT')
            }}</span>
          </label>
        </div>
        <div v-show="tab === 'PURCHASE'">
          <label v-if="showCost" class="block mb-4 sm:w-1/3">
            {{ $t('CATALOG.FORM.COST') }}
            <input v-model="form.cost" type="number" min="0" step="0.01" />
            <span class="text-xs text-slate-500 dark:text-slate-400">{{
              $t('CATALOG.FORM.COST_HINT')
            }}</span>
          </label>
          <div class="grid grid-cols-1 gap-x-4 sm:grid-cols-3">
            <label>
              {{ $t('CATALOG.ZEUS.PURCHASE_UNIT') }}
              <input v-model="form.purchase_unit" type="text" maxlength="20" />
              <span class="text-xs text-slate-500 dark:text-slate-400">{{
                $t('CATALOG.ZEUS.PURCHASE_UNIT_HINT')
              }}</span>
            </label>
            <label>
              {{ $t('CATALOG.ZEUS.PURCHASE_UNIT_CONTENT') }}
              <input
                v-model="form.purchase_unit_content"
                type="number"
                min="0.00001"
                step="any"
              />
              <span class="text-xs text-slate-500 dark:text-slate-400">{{
                $t('CATALOG.ZEUS.PURCHASE_UNIT_CONTENT_HINT')
              }}</span>
            </label>
            <label>
              {{ $t('CATALOG.ZEUS.UNIT_WEIGHT') }}
              <input
                v-model="form.unit_weight"
                type="number"
                min="0"
                step="any"
              />
            </label>
          </div>
        </div>
        <div v-show="tab === 'KIT'">
          <label class="flex items-start gap-2">
            <input v-model="form.is_kit" type="checkbox" class="m-0 mt-1" />
            <span>
              {{ $t('CATALOG.ZEUS.IS_KIT') }}
              <span class="block text-xs text-slate-500 dark:text-slate-400">
                {{ $t('CATALOG.ZEUS.IS_KIT_HINT') }}
              </span>
            </span>
          </label>
          <div v-if="form.is_kit" class="flex flex-col gap-2 mb-4">
            <span>{{ $t('CATALOG.ZEUS.COMPONENTS') }}</span>
            <p
              v-if="!form.components.length"
              class="mb-0 text-xs text-slate-500"
            >
              {{ $t('CATALOG.ZEUS.COMPONENTS_EMPTY') }}
            </p>
            <table v-else class="w-full text-sm">
              <thead>
                <tr class="text-left text-slate-500">
                  <th class="py-1 font-medium">
                    {{ $t('CATALOG.FORM.NAME') }}
                  </th>
                  <th class="w-28 py-1 font-medium">
                    {{ $t('CATALOG.ZEUS.COMPONENT_QUANTITY') }}
                  </th>
                  <th class="py-1 font-medium">
                    {{ $t('CATALOG.ZEUS.COMPONENT_REPLACEABLE') }}
                  </th>
                  <th class="py-1 font-medium">
                    {{ $t('CATALOG.ZEUS.COMPONENT_UNITS_EDITABLE') }}
                  </th>
                  <th class="w-8" />
                </tr>
              </thead>
              <tbody>
                <tr
                  v-for="(row, index) in form.components"
                  :key="row.component_id"
                >
                  <td class="py-1 pr-2">
                    {{ row.name }}
                    <small v-if="row.sku" class="text-slate-500">
                      · {{ row.sku }}
                    </small>
                  </td>
                  <td class="py-1 pr-2">
                    <input
                      v-model="row.quantity"
                      type="number"
                      min="0.00001"
                      step="any"
                      class="!mb-0"
                    />
                  </td>
                  <td class="py-1">
                    <input
                      v-model="row.replaceable"
                      type="checkbox"
                      class="m-0"
                    />
                  </td>
                  <td class="py-1">
                    <input
                      v-model="row.units_editable"
                      type="checkbox"
                      class="m-0"
                    />
                  </td>
                  <td class="py-1 text-center">
                    <woot-button
                      size="tiny"
                      variant="clear"
                      color-scheme="secondary"
                      icon="dismiss"
                      @click.prevent="removeComponent(index)"
                    />
                  </td>
                </tr>
              </tbody>
            </table>
            <CatalogPicker
              :allow-free="false"
              :placeholder="$t('CATALOG.ZEUS.COMPONENT_ADD')"
              @select="addComponent"
            />
          </div>
        </div>
        <div
          class="sticky bottom-0 z-10 flex justify-end gap-2 px-8 py-3 mt-4 -mx-8 bg-white border-t dark:bg-slate-800 border-slate-50 dark:border-slate-700"
        >
          <button type="button" class="button clear" @click="$emit('close')">
            {{ $t('CATALOG.FORM.CANCEL') }}
          </button>
          <woot-submit-button
            :loading="saving"
            :button-text="$t('CATALOG.FORM.SAVE')"
          />
        </div>
      </form>
    </div>
  </woot-modal>
</template>
