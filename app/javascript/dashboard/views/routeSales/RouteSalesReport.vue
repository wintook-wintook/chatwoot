<!--
  Informes › Venta en ruta: efectividad por vendedor (visitas, con pedido, no compró y por qué, lo vendido) y
  repartos por chofer (entregas, parciales, devoluciones, efectivo y diferencias al liquidar).
-->
<script>
import RouteSalesAPI from 'dashboard/api/routeSales';
import { money, todayISO } from './helpers';

const T = 'ROUTE_SALES.REPORT';

export default {
  name: 'RouteSalesReport',
  data() {
    const today = todayISO();
    return { from: `${today.slice(0, 8)}01`, to: today, report: null };
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    money,
    // «No compró» por motivo: «Tenía producto 4 · Cerrado 2»
    reasonsText(reasons) {
      return Object.entries(reasons)
        .map(
          ([key, n]) => `${this.$t(`ROUTE_SALES.TODAY.REASONS.${key}`)} ${n}`
        )
        .join(' · ');
    },
    async load() {
      const { data } = await RouteSalesAPI.report({
        from: this.from,
        to: this.to,
      });
      this.report = data;
    },
  },
};
</script>

<template>
  <div class="flex flex-col w-full h-full p-6 overflow-y-auto">
    <div class="flex flex-col w-full max-w-5xl gap-4 mx-auto">
      <header class="flex flex-wrap items-end justify-between gap-3">
        <h1 class="m-0 text-xl font-semibold text-slate-900 dark:text-slate-25">
          {{ t('TITLE') }}
        </h1>
        <div class="flex gap-2">
          <input v-model="from" type="date" class="!mb-0 !h-8" @change="load" />
          <input v-model="to" type="date" class="!mb-0 !h-8" @change="load" />
        </div>
      </header>
      <template v-if="report">
        <section class="p-4 bg-white rounded-lg dark:bg-slate-800">
          <h2 class="m-0 mb-2 text-sm font-semibold">{{ t('SELLERS') }}</h2>
          <p v-if="!report.sellers.length" class="m-0 text-sm text-slate-500">
            {{ t('EMPTY') }}
          </p>
          <div
            v-for="s in report.sellers"
            :key="s.user"
            class="flex flex-wrap gap-3 py-1 text-sm border-b border-slate-50"
          >
            <span class="flex-1 font-medium">{{ s.user }}</span>
            <span>{{
              t('VISITS', { v: s.visits, o: s.ordered, e: s.effectiveness })
            }}</span>
            <span class="tabular-nums">{{ money(s.sold) }}</span>
            <span v-if="s.expenses" class="text-slate-500 tabular-nums">
              {{ t('EXPENSES', { amount: money(s.expenses) }) }}
            </span>
            <span
              v-if="Object.keys(s.reasons || {}).length"
              class="w-full text-xs text-slate-500"
            >
              {{ reasonsText(s.reasons) }}
            </span>
          </div>
        </section>
        <section class="p-4 bg-white rounded-lg dark:bg-slate-800">
          <h2 class="m-0 mb-2 text-sm font-semibold">{{ t('DRIVERS') }}</h2>
          <p v-if="!report.drivers.length" class="m-0 text-sm text-slate-500">
            {{ t('EMPTY') }}
          </p>
          <div
            v-for="d in report.drivers"
            :key="d.driver || 'none'"
            class="flex flex-wrap gap-3 py-1 text-sm border-b border-slate-50"
          >
            <span class="flex-1 font-medium">{{ d.driver || '—' }}</span>
            <span>{{
              t('DELIVERIES', {
                d: d.delivered,
                n: d.orders,
                p: d.partial,
                r: d.returned,
              })
            }}</span>
            <span class="tabular-nums">{{ money(d.cash) }}</span>
            <span :class="d.difference < 0 ? 'text-red-600' : 'text-slate-500'">
              {{ t('DIFFERENCE', { diff: money(d.difference) }) }}
            </span>
            <span v-if="d.expenses" class="text-slate-500 tabular-nums">
              {{ t('EXPENSES', { amount: money(d.expenses) }) }}
            </span>
          </div>
        </section>
      </template>
    </div>
  </div>
</template>
