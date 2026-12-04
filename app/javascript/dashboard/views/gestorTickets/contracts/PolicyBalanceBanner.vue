<!--
  Plan-Organizador-Sectores F1.2 «Lo incluido en la póliza» — en el detalle del caso: cuánto le queda al cliente
  de lo que incluye su contrato (horas, casos o visitas del periodo). Ámbar al 80 %, rojo si ya se pasó.
-->
<script>
export default {
  name: 'PolicyBalanceBanner',
  props: { balances: { type: Array, default: () => [] } },
  methods: {
    tone(item) {
      if (item.percent >= 100) return 'border-red-200 bg-red-50 text-red-800';
      if (item.percent >= 80)
        return 'border-amber-200 bg-amber-50 text-amber-800';
      return 'border-slate-200 bg-slate-50 text-slate-700 dark:bg-slate-800 dark:text-slate-200 dark:border-slate-700';
    },
  },
};
</script>

<template>
  <div v-if="balances.length" class="flex flex-col gap-2">
    <div
      v-for="item in balances"
      :key="item.contract_id"
      class="flex flex-wrap items-center gap-2 px-3 py-2 text-sm border rounded-lg"
      :class="tone(item)"
      data-test="policy-balance"
    >
      <span class="font-medium">{{ item.title }}:</span>
      <span>{{ item.text }}</span>
      <span class="text-xs opacity-75">
        {{ $t('CONTRACTS.INCLUDED.PERIOD', { from: item.from, to: item.to }) }}
      </span>
    </div>
  </div>
</template>
