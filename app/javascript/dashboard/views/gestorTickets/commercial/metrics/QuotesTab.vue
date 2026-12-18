<!--
  Plan-Catalogo-Cotizaciones V1 — Dashboard de ventas › Cotizaciones. Cuenta
  también las cotizaciones sueltas (sin oportunidad).
  2026-12-17: con el período y el vendedor de la página. «Hoy» = las vivas;
  «En el período» = las que el cliente aceptó o rechazó en esas fechas.
-->
<script>
import QuotesAPI from 'dashboard/api/quotes';
import { formatMoney } from 'dashboard/helper/caseCommercial';
import KpiTile from './KpiTile.vue';

const T = 'QUOTES.SUMMARY.DASHBOARD';

export default {
  name: 'QuotesTab',
  components: { KpiTile },
  props: {
    // { from, to (segundos), assigneeId } — de CommercialMetrics.
    baseFilters: { type: Object, default: () => ({}) },
  },
  data() {
    return { summary: null, loading: true };
  },
  computed: {
    groups() {
      const s = this.summary;
      if (!s) return [];
      return [
        {
          key: 'TODAY',
          tiles: [
            { key: 'SENT', value: s.sent },
            { key: 'IN_PLAY', value: this.amounts(s.in_play) },
            { key: 'EXPIRED', value: s.expired, warn: s.expired > 0 },
          ],
        },
        {
          key: 'PERIOD',
          tiles: [
            {
              key: 'WON',
              value: this.amounts(s.won_amounts),
              params: { count: s.won_count || 0 },
            },
            {
              key: 'ACCEPTANCE',
              value: this.pct(s.acceptance_rate),
              params: { won: s.won_count || 0, decided: s.decided_count || 0 },
            },
            {
              key: 'RESPONSE',
              value:
                s.avg_response_days === null
                  ? '—'
                  : this.$t('QUOTES.SUMMARY.DAYS', {
                      days: s.avg_response_days,
                    }),
            },
          ],
        },
      ];
    },
  },
  watch: {
    baseFilters: { deep: true, immediate: true, handler: 'fetch' },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async fetch() {
      const { from, to, assigneeId } = this.baseFilters;
      this.loading = true;
      try {
        const { data } = await QuotesAPI.summary({
          since: from,
          until: to,
          assignee_id: assigneeId,
        });
        this.summary = data;
      } finally {
        this.loading = false;
      }
    },
    pct(value) {
      return value === null || value === undefined ? '—' : `${value}%`;
    },
    amounts(list) {
      if (!list || !list.length) return '—';
      return list.map(a => formatMoney(a.amount, a.currency)).join(' · ');
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-4" :class="loading ? 'opacity-60' : ''">
    <section
      v-for="group in groups"
      :key="group.key"
      class="flex flex-col gap-2"
    >
      <h2 class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100">
        {{ t(group.key) }}
      </h2>
      <div class="grid gap-3 grid-cols-[repeat(auto-fit,minmax(200px,1fr))]">
        <KpiTile
          v-for="tile in group.tiles"
          :key="tile.key"
          :label="t(`${tile.key}.LABEL`)"
          :sub="t(`${tile.key}.SUB`, tile.params)"
          :value="tile.value"
          :warn="tile.warn"
        />
      </div>
    </section>
    <section
      v-if="summary && summary.by_assignee.length"
      class="p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
    >
      <h3
        class="m-0 mb-2 text-sm font-semibold text-slate-700 dark:text-slate-200"
      >
        {{ t('BY_ASSIGNEE') }}
      </h3>
      <table class="w-full text-sm">
        <thead>
          <tr class="text-left text-slate-500 dark:text-slate-400">
            <th class="py-1 font-medium">
              {{ $t('QUOTES.COLUMNS.ASSIGNEE') }}
            </th>
            <th class="py-1 font-medium text-right">
              {{ t('DECIDED') }}
            </th>
            <th class="py-1 font-medium text-right">
              {{ $t('QUOTES.SUMMARY.WON') }}
            </th>
            <th class="py-1 font-medium text-right">
              {{ t('ACCEPTANCE.LABEL') }}
            </th>
          </tr>
        </thead>
        <tbody class="divide-y divide-slate-50 dark:divide-slate-700">
          <tr v-for="row in summary.by_assignee" :key="row.assignee_id">
            <td class="py-1">{{ row.name }}</td>
            <td class="py-1 text-right">{{ row.quotes }}</td>
            <td class="py-1 text-right">{{ row.won }}</td>
            <td class="py-1 text-right">
              {{
                row.acceptance_rate === null ? '—' : `${row.acceptance_rate}%`
              }}
            </td>
          </tr>
        </tbody>
      </table>
    </section>
  </div>
</template>
