<!--
  «Comprometido por tipo de oportunidad» (Dinero en juego, 2026-12-04): por tipo y
  moneda, lo abierto, lo comprometido por el cliente partido por la fecha que
  prometió (vencido · esta semana · resto del mes · después), lo probable (lo no
  comprometido, ponderado) y qué parte está comprometida. Una fila de total por
  moneda. Clic en un tipo: su lista ya filtrada en «Solo comprometidas».
  Datos: report.committed_by_type (PipelineCommittedByType).
-->
<script>
import { moneyList } from 'dashboard/helper/caseCommercial';
import {
  CLASS_VIEW_ROUTES,
  loadCaseState,
  saveCaseState,
} from 'dashboard/helper/caseClasses';
import {
  DEFAULT_COMMERCIAL_RESULT,
  emptyFineFilters,
} from 'dashboard/helper/caseFilters';

const T = 'CASE_TICKETS.COMMERCIAL.METRICS.COMMITTED_BY_TYPE';
const SUMS = [
  'open_count',
  'open_amount',
  'committed_count',
  'committed_amount',
  'overdue',
  'this_week',
  'rest_of_month',
  'later',
  'probable',
];

// Una fila de total por moneda (nunca se suman pesos con dólares).
export const totalsByCurrency = rows => {
  const byCurrency = {};
  rows.forEach(row => {
    const total = byCurrency[row.currency] || { currency: row.currency };
    SUMS.forEach(key => {
      total[key] = (total[key] || 0) + (row[key] || 0);
    });
    byCurrency[row.currency] = total;
  });
  return Object.values(byCurrency).map(total => ({
    ...total,
    committed_percent: total.open_amount
      ? Math.round((total.committed_amount * 100) / total.open_amount)
      : null,
  }));
};

export default {
  name: 'CommittedByType',
  props: {
    rows: { type: Array, default: () => [] },
  },
  computed: {
    totals() {
      return totalsByCurrency(this.rows);
    },
    accountId() {
      return this.$route.params.accountId;
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    amount(row, key) {
      return row[key]
        ? moneyList([{ currency: row.currency, amount: row[key] }])
        : '—';
    },
    countAmount(row, countKey, amountKey) {
      return row[countKey]
        ? `${row[countKey]} · ${this.amount(row, amountKey)}`
        : '—';
    },
    percent(row) {
      return row.committed_percent === null ||
        row.committed_percent === undefined
        ? '—'
        : `${row.committed_percent}%`;
    },
    // La lista de oportunidades de ese tipo, solo las comprometidas (como «Lo que necesita tu atención»).
    openType(row) {
      const caseClass = 'commercial';
      const st = loadCaseState(this.accountId, caseClass);
      saveCaseState(this.accountId, caseClass, {
        scope: 'all',
        sla: true,
        committed: true,
        search: '',
        type: row.case_type_id ? String(row.case_type_id) : '',
        fine: { ...emptyFineFilters(), internal_use: 'exclude' },
        list: {
          ...(st.list || {}),
          status: 'pending',
          outcome: DEFAULT_COMMERCIAL_RESULT,
          stage: '',
          currentPage: 1,
          viewId: '',
        },
      });
      this.$router.push({
        name: CLASS_VIEW_ROUTES.list,
        params: { accountId: this.accountId, caseClass },
      });
    },
  },
};
</script>

<template>
  <section
    class="p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
    data-test="committed-by-type"
  >
    <h2
      class="m-0 mb-1 text-sm font-semibold text-slate-800 dark:text-slate-100"
    >
      {{ t('TITLE') }}
    </h2>
    <p class="m-0 mb-3 text-xs text-slate-500 dark:text-slate-400">
      {{ t('HELP') }}
    </p>
    <p
      v-if="!rows.length"
      class="m-0 text-sm text-slate-400 dark:text-slate-500"
    >
      {{ t('EMPTY') }}
    </p>
    <div v-else class="overflow-x-auto">
      <table class="w-full text-sm whitespace-nowrap">
        <thead>
          <tr class="text-xs text-left uppercase text-slate-500">
            <th class="py-1 pr-3">{{ t('TYPE') }}</th>
            <th class="py-1 pr-3 text-right">{{ t('OPEN') }}</th>
            <th class="py-1 pr-3 text-right">{{ t('COMMITTED') }}</th>
            <th class="py-1 pr-3 text-right">{{ t('OVERDUE') }}</th>
            <th class="py-1 pr-3 text-right">{{ t('THIS_WEEK') }}</th>
            <th class="py-1 pr-3 text-right">{{ t('REST_OF_MONTH') }}</th>
            <th class="py-1 pr-3 text-right">{{ t('LATER') }}</th>
            <th class="py-1 pr-3 text-right" :title="t('PROBABLE_HINT')">
              {{ t('PROBABLE') }}
            </th>
            <th class="py-1 text-right">{{ t('PERCENT') }}</th>
          </tr>
        </thead>
        <tbody class="text-slate-700 dark:text-slate-200">
          <tr
            v-for="row in rows"
            :key="`${row.case_type_id}-${row.currency}`"
            class="border-t cursor-pointer border-slate-50 dark:border-slate-700 hover:bg-slate-25 dark:hover:bg-slate-700/40"
            :title="t('OPEN_LIST')"
            @click="openType(row)"
          >
            <td class="py-1.5 pr-3 font-medium text-woot-600">
              {{ row.case_type_name || t('NO_TYPE') }}
            </td>
            <td class="py-1.5 pr-3 text-right">
              {{ countAmount(row, 'open_count', 'open_amount') }}
            </td>
            <td
              class="py-1.5 pr-3 text-right font-semibold text-teal-800 dark:text-teal-200"
            >
              {{ countAmount(row, 'committed_count', 'committed_amount') }}
            </td>
            <td
              class="py-1.5 pr-3 text-right"
              :class="{ 'text-red-600 font-semibold': row.overdue }"
            >
              {{ amount(row, 'overdue') }}
            </td>
            <td class="py-1.5 pr-3 text-right">
              {{ amount(row, 'this_week') }}
            </td>
            <td class="py-1.5 pr-3 text-right">
              {{ amount(row, 'rest_of_month') }}
            </td>
            <td class="py-1.5 pr-3 text-right">{{ amount(row, 'later') }}</td>
            <td class="py-1.5 pr-3 text-right text-slate-500">
              {{ amount(row, 'probable') }}
            </td>
            <td class="py-1.5 text-right">{{ percent(row) }}</td>
          </tr>
          <tr
            v-for="total in totals"
            :key="`total-${total.currency}`"
            class="font-semibold border-t-2 border-slate-100 dark:border-slate-600"
          >
            <td class="py-1.5 pr-3">
              {{ t('TOTAL', { currency: total.currency || '' }) }}
            </td>
            <td class="py-1.5 pr-3 text-right">
              {{ countAmount(total, 'open_count', 'open_amount') }}
            </td>
            <td class="py-1.5 pr-3 text-right text-teal-800 dark:text-teal-200">
              {{ countAmount(total, 'committed_count', 'committed_amount') }}
            </td>
            <td
              class="py-1.5 pr-3 text-right"
              :class="{ 'text-red-600': total.overdue }"
            >
              {{ amount(total, 'overdue') }}
            </td>
            <td class="py-1.5 pr-3 text-right">
              {{ amount(total, 'this_week') }}
            </td>
            <td class="py-1.5 pr-3 text-right">
              {{ amount(total, 'rest_of_month') }}
            </td>
            <td class="py-1.5 pr-3 text-right">
              {{ amount(total, 'later') }}
            </td>
            <td class="py-1.5 pr-3 text-right text-slate-500">
              {{ amount(total, 'probable') }}
            </td>
            <td class="py-1.5 text-right">{{ percent(total) }}</td>
          </tr>
        </tbody>
      </table>
    </div>
  </section>
</template>
