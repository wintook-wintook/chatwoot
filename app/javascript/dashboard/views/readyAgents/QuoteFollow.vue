<!--
  «Atención a prospectos» › Seguimiento › «Después de mandarle su cotización» (2026-12-08): a los cuántos días le pregunta
  si la pudo revisar y con qué plantilla si ya pasaron 24 h (Motor2::QuoteFollowUpJob). Antes iba en Precios y cotización.
  v-model = form.settings.quote
-->
<script>
import TemplateEye from './TemplateEye.vue';

export default {
  name: 'QuoteFollow',
  components: { TemplateEye },
  model: { prop: 'value', event: 'input' },
  props: {
    value: { type: Object, required: true },
    templates: { type: Array, default: () => [] },
  },
  emits: ['input'],
  computed: {
    quote() {
      return this.value || {};
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`READY_AGENTS.PRICE_QUOTE.${key}`, params);
    },
    setQuote(field, val) {
      this.$emit('input', { ...this.quote, [field]: val });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-2">
    <label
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
    <template v-if="quote.follow !== false">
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
  </div>
</template>
