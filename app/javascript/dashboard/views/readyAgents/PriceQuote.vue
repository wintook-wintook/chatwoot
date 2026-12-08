<!--
  «Atención a prospectos» › Precios y cotización (2026-12-08): dar un precio es empezar una cotización. Junta lo que
  antes estaba en tres lugares («¿Dónde están tus productos y precios?» y «Cómo ofrece» de Qué sabe, y la pestaña
  Cotizaciones con «Ir armando la cuenta»), con una sola elección de cómo maneja los precios (price_flow) que no se
  puede contradecir. Al elegir, deja también price_mode y quote.mode / quote.cart como los lee el motor
  (Motor2::Functions::ProspectPriceFlow manda igual en el servidor).
  v-model = form.settings
-->
<script>
import UnitOffer from './UnitOffer.vue';
import TemplateEye from './TemplateEye.vue';

export const PRICE_BY_FLOW = {
  quote: 'always',
  asked: 'asked',
  advisor: 'advisor',
  none: 'advisor',
};

// Lo que el motor hace con cada elección (igual que ProspectPriceFlow en el servidor).
export const settingsFor = (settings, builds) => {
  const flow = settings.price_source === 'none' ? 'none' : settings.price_flow;
  const quote = settings.quote || {};
  let mode = 'off';
  if (builds && flow === 'advisor') mode = 'draft';
  if (builds && ['quote', 'asked'].includes(flow)) {
    mode = quote.mode === 'send' ? 'send' : 'draft';
  }
  return {
    ...settings,
    price_flow: flow,
    price_mode: PRICE_BY_FLOW[flow] || 'always',
    quote: { ...quote, mode, cart: mode !== 'off' && flow !== 'advisor' },
  };
};

// Los agentes de antes: la elección que corresponde a lo que tenían.
export const flowOf = settings => {
  if (settings.price_flow) return settings.price_flow;
  if (settings.price_source === 'none') return 'none';
  if (settings.price_mode === 'advisor') {
    return (settings.quote || {}).mode === 'off' ? 'none' : 'advisor';
  }
  return settings.price_mode === 'asked' ? 'asked' : 'quote';
};

export default {
  name: 'PriceQuote',
  components: { UnitOffer, TemplateEye },
  model: { prop: 'value', event: 'input' },
  props: {
    value: { type: Object, required: true },
    // ¿Dónde están tus productos y precios? (las del asistente: Catálogo, hojas, Inventario, predefinidas, no doy).
    priceOptions: { type: Array, default: () => [] },
    unitTypes: { type: Array, default: () => [] },
    hasCatalog: { type: Boolean, default: false },
    templates: { type: Array, default: () => [] },
    // No contesta dudas («Cómo platica»): no busca precios en ninguna fuente.
    disabled: { type: Boolean, default: false },
    sheetFaq: { type: Boolean, default: false },
  },
  emits: ['input'],
  computed: {
    // Armar la cotización solo con los precios del Catálogo.
    builds() {
      return this.value.price_source === 'catalog' && this.hasCatalog;
    },
    flows() {
      // «No contesta dudas» (Cómo platica): solo pregunta y califica, no da precios ni cotiza.
      if (this.disabled || this.value.price_source === 'none') return ['none'];
      return this.builds
        ? ['quote', 'asked', 'advisor', 'none']
        : ['quote', 'asked', 'none'];
    },
    quote() {
      return this.value.quote || {};
    },
    quoting() {
      return this.quote.mode && this.quote.mode !== 'off';
    },
  },
  watch: {
    disabled: {
      immediate: true,
      handler(off) {
        if (off && this.value.price_flow !== 'none')
          this.emit({ price_flow: 'none' });
      },
    },
    // Si cambia la fuente, la elección se vuelve a acomodar (p. ej. sin Catálogo ya no arma la cotización).
    'value.price_source'() {
      const flow = this.flows.includes(this.value.price_flow)
        ? this.value.price_flow
        : this.flows[0];
      this.emit({ price_flow: flow });
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`READY_AGENTS.PRICE_QUOTE.${key}`, params);
    },
    emit(changes) {
      this.$emit(
        'input',
        settingsFor({ ...this.value, ...changes }, this.builds)
      );
    },
    setQuote(field, val) {
      this.emit({ quote: { ...this.quote, [field]: val } });
    },
    flowLabel(flow) {
      return this.t(`FLOWS.${flow}${this.builds ? '' : '_NO_QUOTE'}`);
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-2.5" data-test="price-quote">
    <fieldset
      class="flex flex-col gap-1 p-2 m-0 border rounded-md border-slate-100 dark:border-slate-700"
      :disabled="disabled"
      :class="{ 'opacity-50': disabled }"
    >
      <legend
        class="px-1 text-xs font-medium text-slate-600 dark:text-slate-300"
      >
        {{ t('SOURCE') }}
      </legend>
      <label
        v-for="option in priceOptions"
        :key="option.value"
        class="flex items-start gap-2 text-sm cursor-pointer text-slate-700 dark:text-slate-200"
      >
        <input
          type="radio"
          class="!m-0 mt-1 shrink-0"
          :checked="value.price_source === option.value"
          @change="emit({ price_source: option.value })"
        />
        <span>
          {{ option.label }}
          <span v-if="option.about" class="block text-xs text-slate-500">
            {{ option.about }}
          </span>
        </span>
      </label>
      <p v-if="sheetFaq" class="m-0 text-xs text-amber-700">
        {{ t('SHEET_FAQ') }}
      </p>
    </fieldset>

    <fieldset
      class="flex flex-col gap-1 p-2 m-0 border rounded-md border-slate-100 dark:border-slate-700"
    >
      <legend
        class="px-1 text-xs font-medium text-slate-600 dark:text-slate-300"
      >
        {{ t('FLOW') }}
      </legend>
      <label
        v-for="flow in flows"
        :key="flow"
        class="flex items-start gap-2 text-sm cursor-pointer"
        :data-test="`flow-${flow}`"
      >
        <input
          type="radio"
          class="!m-0 mt-1 shrink-0"
          :checked="value.price_flow === flow"
          @change="emit({ price_flow: flow })"
        />
        <span>
          {{ flowLabel(flow) }}
          <span v-if="flow === 'quote'" class="text-xs text-woot-600">
            {{ t('RECOMMENDED') }}
          </span>
        </span>
      </label>
      <p v-if="disabled" class="m-0 text-xs text-amber-700">
        {{ t('NO_DOUBTS') }}
      </p>
      <p
        v-else-if="!builds && value.price_source !== 'none'"
        class="m-0 text-xs text-slate-500"
      >
        {{ hasCatalog ? t('ONLY_CATALOG') : t('NO_CATALOG') }}
      </p>
    </fieldset>

    <fieldset
      v-if="builds && ['quote', 'asked'].includes(value.price_flow)"
      class="flex flex-col gap-1 p-2 m-0 border rounded-md border-slate-100 dark:border-slate-700"
    >
      <legend
        class="px-1 text-xs font-medium text-slate-600 dark:text-slate-300"
      >
        {{ t('WHEN_ASKED') }}
      </legend>
      <label
        v-for="mode in ['draft', 'send']"
        :key="mode"
        class="flex items-start gap-2 text-sm cursor-pointer"
      >
        <input
          type="radio"
          class="!m-0 mt-1 shrink-0"
          :checked="quote.mode === mode"
          @change="setQuote('mode', mode)"
        />
        <span>
          {{ t(`SEND.${mode}`) }}
          <span v-if="mode === 'draft'" class="text-xs text-woot-600">
            {{ t('RECOMMENDED') }}
          </span>
        </span>
      </label>
    </fieldset>

    <fieldset
      v-if="quoting"
      class="flex flex-col gap-1 p-2 m-0 border rounded-md border-slate-100 dark:border-slate-700"
      data-test="quote-when"
    >
      <legend
        class="px-1 text-xs font-medium text-slate-600 dark:text-slate-300"
      >
        {{ t('AFTER.TITLE') }}
      </legend>
      <label
        v-for="after in [true, false]"
        :key="String(after)"
        class="flex items-start gap-2 text-sm cursor-pointer"
      >
        <input
          type="radio"
          class="!m-0 mt-1 shrink-0"
          :checked="(quote.after_questions !== false) === after"
          @change="setQuote('after_questions', after)"
        />
        <span>
          {{ t(after ? 'AFTER.YES' : 'AFTER.NO') }}
          <span v-if="after" class="text-xs text-woot-600">
            {{ t('RECOMMENDED') }}
          </span>
        </span>
      </label>
    </fieldset>

    <UnitOffer
      :value="value"
      :unit-types="unitTypes"
      :disabled="disabled"
      :show-price="false"
      @input="v => emit(v)"
    />

    <label
      v-if="quoting"
      class="flex flex-wrap items-center gap-2 text-xs text-slate-700 dark:text-slate-200"
      data-test="quote-follow"
    >
      <input
        type="checkbox"
        class="!m-0"
        :checked="quote.follow !== false"
        @change="setQuote('follow', $event.target.checked)"
      />
      {{ t('FOLLOW') }}
      <select
        class="!mb-0 !w-20"
        :value="quote.follow_days || 3"
        :disabled="quote.follow === false"
        @change="setQuote('follow_days', Number($event.target.value))"
      >
        <option v-for="d in [1, 2, 3, 5, 7]" :key="d" :value="d">
          {{ d }}
        </option>
      </select>
      {{ t(quote.mode === 'draft' ? 'DAYS_DRAFT' : 'DAYS') }}
    </label>
    <template v-if="quoting && quote.follow !== false">
      <label class="block">
        <span
          class="block mb-1 text-xs font-medium text-slate-600 dark:text-slate-300"
        >
          {{ t('TEMPLATE') }}
        </span>
        <select
          class="!mb-0"
          :value="quote.template || ''"
          @change="setQuote('template', $event.target.value)"
        >
          <option value="">{{ t('NO_TEMPLATE_OPTION') }}</option>
          <option v-for="name in templates" :key="name" :value="name">
            {{ name }}
          </option>
        </select>
      </label>
      <p v-if="!quote.template" class="m-0 text-xs text-amber-700">
        {{ t('TEMPLATE_WARN') }}
      </p>
      <p v-else class="flex items-center gap-1 m-0 text-xs text-slate-500">
        <TemplateEye :key="quote.template" :name="quote.template" />
      </p>
    </template>
    <p class="m-0 text-xs text-slate-500">
      {{
        quoting
          ? t(quote.after_questions === false ? 'HINT_QUOTING' : 'HINT_AFTER')
          : t('HINT_NO_QUOTE')
      }}
    </p>
  </div>
</template>
