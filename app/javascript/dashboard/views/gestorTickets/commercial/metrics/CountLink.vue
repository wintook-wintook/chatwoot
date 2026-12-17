<!--
  Un número de una tabla de métricas que abre la lista de esos casos (2026-12-17).
  En cero no hay qué abrir: sale como texto.
-->
<script>
export default {
  name: 'CountLink',
  props: { count: { type: Number, default: 0 } },
  emits: ['open'],
};
</script>

<template>
  <button
    v-if="count"
    type="button"
    class="tabular-nums text-woot-600 dark:text-woot-300 hover:underline"
    :title="$t('CASE_TICKETS.METRICS.SEE_LIST')"
    @click="$emit('open')"
  >
    {{ count }}
  </button>
  <span v-else class="tabular-nums">{{ count }}</span>
</template>
