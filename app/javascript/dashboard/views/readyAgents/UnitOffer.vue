<!--
  Plan-Venta-Unidades U2 — «Atención a prospectos» › Qué sabe: el Inventario de unidades (además de otra fuente y qué
  tipos ofrece) y «Cómo ofrece» (cuántas opciones, si da el precio, fotos y si no hay lo que busca), que sirve también
  al Catálogo. Sin contestar, el agente sigue como siempre (Motor2::Functions::ProspectUnits).
  2026-12-08: «Cómo ofrece» solo sale si ofrece del Catálogo o del Inventario (con predefinidas, una hoja o «no doy
  precios» no hace nada); «Si no hay lo que busca» también lo usa el Catálogo (Motor2::Skills::Recommend).
  v-model = form.settings (offer_count, price_mode, photos_mode, no_match, units_too, unit_type_ids).
-->
<script>
const COUNTS = ['', '1', '2', '3', '4', '5', '10', '20'];
const PRICE_MODES = ['always', 'asked', 'advisor'];
const PHOTO_MODES = ['cover', 'ask', 'none'];
const NO_MATCH = ['similar', 'similar_ask', 'ask', 'advisor'];

export default {
  name: 'UnitOffer',
  props: {
    value: { type: Object, required: true },
    // Los tipos de unidad activos (con el módulo prendido); vacío = sin Inventario.
    unitTypes: { type: Array, default: () => [] },
    disabled: { type: Boolean, default: false },
    // En «Precios y cotización» si da el precio lo decide esa elección: aquí no se pregunta (2026-12-08).
    showPrice: { type: Boolean, default: true },
  },
  emits: ['input'],
  data() {
    return { COUNTS, PRICE_MODES, PHOTO_MODES, NO_MATCH };
  },
  computed: {
    typeNames() {
      return this.unitTypes.map(t => t.plural_name).join(', ');
    },
    // «También ofrece el Inventario»: con otra fuente que sí da productos.
    canAddUnits() {
      return (
        this.unitTypes.length > 0 &&
        !['units', 'none'].includes(this.value.price_source)
      );
    },
    unitsOn() {
      return (
        this.unitTypes.length > 0 &&
        (this.value.price_source === 'units' ||
          (this.canAddUnits && this.value.units_too))
      );
    },
    // Ofrece productos concretos: del Catálogo o del Inventario de unidades.
    offers() {
      return this.value.price_source === 'catalog' || this.unitsOn;
    },
    typeIds() {
      return (this.value.unit_type_ids || []).map(Number);
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`READY_AGENTS.KNOWS.${key}`, params);
    },
    set(key, val) {
      this.$emit('input', { ...this.value, [key]: val });
    },
    toggleType(id) {
      const ids = this.typeIds.includes(id)
        ? this.typeIds.filter(x => x !== id)
        : [...this.typeIds, id];
      this.set('unit_type_ids', ids);
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-2">
    <label
      v-if="canAddUnits"
      class="flex items-start gap-2 text-sm cursor-pointer text-slate-700 dark:text-slate-200"
    >
      <input
        type="checkbox"
        class="!m-0 mt-1 shrink-0"
        :checked="!!value.units_too"
        :disabled="disabled"
        @change="set('units_too', $event.target.checked)"
      />
      {{ t('UNITS.TOO', { types: typeNames }) }}
    </label>
    <div
      v-if="unitsOn"
      class="flex flex-col gap-1 p-2 border rounded-md border-slate-100 dark:border-slate-700"
    >
      <template v-if="unitTypes.length > 1">
        <span class="text-xs font-medium text-slate-600 dark:text-slate-300">
          {{ t('UNITS.TYPES') }}
        </span>
        <label
          v-for="unitType in unitTypes"
          :key="unitType.id"
          class="flex items-center gap-2 text-sm cursor-pointer"
        >
          <input
            type="checkbox"
            class="!m-0"
            :checked="typeIds.includes(unitType.id)"
            :disabled="disabled"
            @change="toggleType(unitType.id)"
          />
          {{ unitType.plural_name }}
        </label>
      </template>
      <p class="m-0 text-xs text-slate-500">{{ t('UNITS.HINT') }}</p>
    </div>

    <fieldset
      v-if="offers"
      class="grid grid-cols-2 gap-2 p-2 m-0 border rounded-md border-slate-100 dark:border-slate-700"
      :disabled="disabled"
    >
      <legend
        class="px-1 text-xs font-medium text-slate-600 dark:text-slate-300"
      >
        {{ t('OFFER.TITLE') }}
      </legend>
      <label class="text-xs">
        {{ t('OFFER.COUNT') }}
        <select
          :value="value.offer_count || ''"
          class="!mb-0"
          @change="set('offer_count', $event.target.value)"
        >
          <option v-for="n in COUNTS" :key="n" :value="n">
            {{ n || '2 – 3' }}
          </option>
        </select>
      </label>
      <label v-if="showPrice" class="text-xs">
        {{ t('OFFER.PRICE') }}
        <select
          :value="value.price_mode || 'always'"
          class="!mb-0"
          @change="set('price_mode', $event.target.value)"
        >
          <option v-for="m in PRICE_MODES" :key="m" :value="m">
            {{ t(`OFFER.PRICE_${m}`) }}
          </option>
        </select>
      </label>
      <label class="text-xs">
        {{ t('OFFER.PHOTOS') }}
        <select
          :value="value.photos_mode || 'cover'"
          class="!mb-0"
          @change="set('photos_mode', $event.target.value)"
        >
          <option v-for="m in PHOTO_MODES" :key="m" :value="m">
            {{ t(`OFFER.PHOTOS_${m}`) }}
          </option>
        </select>
      </label>
      <label class="text-xs">
        {{ t('OFFER.NO_MATCH') }}
        <select
          :value="value.no_match || 'similar'"
          class="!mb-0"
          @change="set('no_match', $event.target.value)"
        >
          <option v-for="m in NO_MATCH" :key="m" :value="m">
            {{ t(`OFFER.NO_MATCH_${m}`) }}
          </option>
        </select>
      </label>
      <p class="col-span-2 m-0 text-xs text-slate-500">
        {{ t('OFFER.COUNT_HINT') }}
      </p>
    </fieldset>
  </div>
</template>
