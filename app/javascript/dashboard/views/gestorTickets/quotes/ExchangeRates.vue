<!--
  Cotización › tipo de cambio (2026-12-08): un campo por moneda extranjera que entra en la cotización (la suya y las de
  origen de sus partidas). Viene del catálogo de Monedas; se ajusta aquí con «Cambiar precios» (si no, solo se ve).
  v-model: { USD: 17.5 }. Emite change al cambiar uno (el editor vuelve a convertir las partidas).
-->
<script>
export default {
  name: 'ExchangeRates',
  props: {
    value: { type: Object, default: () => ({}) },
    codes: { type: Array, default: () => [] },
    local: { type: String, default: 'MXN' },
    editable: { type: Boolean, default: false },
  },
  emits: ['input', 'change'],
  methods: {
    update(code, raw) {
      const rate = Number(raw);
      this.$emit('input', { ...this.value, [code]: rate > 0 ? rate : null });
      this.$emit('change');
    },
  },
};
</script>

<template>
  <div
    v-if="codes.length"
    class="flex flex-wrap gap-3"
    data-test="quote-exchange-rates"
  >
    <label v-for="code in codes" :key="code" class="text-sm">
      {{ $t('QUOTES.EDITOR.EXCHANGE_RATE', { code, local }) }}
      <input
        :value="value[code] || ''"
        type="number"
        min="0"
        step="0.0001"
        class="!mb-0 !w-32"
        :class="{ '!border-red-400': !value[code] }"
        :disabled="!editable"
        :data-test="`quote-rate-${code}`"
        @change="update(code, $event.target.value)"
      />
      <span v-if="!value[code]" class="block text-xs text-red-600">
        {{ $t('QUOTES.EDITOR.EXCHANGE_MISSING') }}
      </span>
    </label>
  </div>
</template>
