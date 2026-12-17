<!--
  @tickets_cases — Plan-Metricas-Comercial: tarjeta de indicador. `delta` (opcional)
  compara con el período anterior: { text, good } — good true/false pinta verde o
  rojo, null gris; la flecha va en el texto (▲ ▼ =), nunca solo el color.
  Con `clickable` la tarjeta es un botón (emite open) con su flechita: abre la lista
  que suma. `warn` pone el triángulo rojo junto a la cifra (algo vencido).
-->
<script>
export default {
  name: 'KpiTile',
  props: {
    label: { type: String, required: true },
    value: { type: [String, Number], default: '—' },
    sub: { type: String, default: '' },
    delta: { type: Object, default: null },
    clickable: { type: Boolean, default: false },
    hint: { type: String, default: '' },
    warn: { type: Boolean, default: false },
  },
  emits: ['open'],
  computed: {
    deltaClass() {
      if (!this.delta || this.delta.good === null) {
        return 'text-slate-500 dark:text-slate-400';
      }
      return this.delta.good
        ? 'text-green-700 dark:text-green-400'
        : 'text-red-700 dark:text-red-400';
    },
  },
};
</script>

<template>
  <component
    :is="clickable ? 'button' : 'div'"
    :type="clickable ? 'button' : null"
    :title="clickable ? hint || $t('CASE_TICKETS.METRICS.SEE_LIST') : null"
    class="flex flex-col items-start p-4 text-left bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
    :class="{
      'justify-start cursor-pointer hover:border-woot-400 dark:hover:border-woot-500':
        clickable,
    }"
    v-on="clickable ? { click: () => $emit('open') } : {}"
  >
    <p
      class="flex items-center w-full gap-1 m-0 text-xs uppercase text-slate-500 dark:text-slate-400"
    >
      <span class="flex-1">{{ label }}</span>
      <fluent-icon
        v-if="clickable"
        icon="chevron-right"
        size="12"
        class="flex-shrink-0 text-woot-500"
      />
    </p>
    <p
      class="flex items-center gap-2 m-0 mt-1 text-xl font-bold tabular-nums text-slate-800 dark:text-slate-100"
    >
      <fluent-icon
        v-if="warn"
        icon="warning"
        size="18"
        class="text-red-600 dark:text-red-400"
      />
      {{ value }}
    </p>
    <p
      v-if="delta"
      class="m-0 mt-1 text-xs font-semibold tabular-nums"
      :class="deltaClass"
    >
      {{ delta.text }}
    </p>
    <p v-if="sub" class="m-0 mt-1 text-xs text-slate-500 dark:text-slate-400">
      {{ sub }}
    </p>
  </component>
</template>
