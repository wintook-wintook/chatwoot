<!--
  «Comprometido por tipo de oportunidad» (pestaña Comprometidas; nació en Dinero en juego, 2026-12-04): por tipo y
  moneda, lo abierto, lo comprometido por el cliente partido por la fecha que
  prometió (vencido · esta semana · resto del mes · después), lo probable (lo no
  comprometido, ponderado) y qué parte está comprometida. Una fila de total por
  moneda. Clic en un tipo (o en el total): emite open con los filtros de la lista
  que suma lo mismo; en una columna de fecha, solo las de esas fechas (CommercialMetrics le
  agrega el vendedor y el equipo de la página y la abre, ver helper/committedList).
  Datos: report.committed_by_type (PipelineCommittedByType).
-->
<script>
import { isoDayFromToday, moneyList } from 'dashboard/helper/caseCommercial';
import { dateRange } from 'dashboard/helper/caseFilters';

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

// '2026-12-31' → '2027-01-01'
const nextDay = day => {
  const [y, m, d] = day.split('-').map(Number);
  return new Date(Date.UTC(y, m - 1, d + 1)).toISOString().slice(0, 10);
};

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
  emits: ['open'],
  computed: {
    totals() {
      return totalsByCurrency(this.rows);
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
    // Las comprometidas de ese tipo y moneda (en la fila de total, de todos los
    // tipos); en una columna de fecha, solo las de esas fechas.
    openRow(row, column = '') {
      this.$emit('open', {
        ...(row.case_type_id ? { caseTypeId: row.case_type_id } : {}),
        currency: row.currency,
        ...this.dates(column),
      });
    },
    // Los mismos cortes que PipelineCommittedByType: ninguna cae en dos columnas.
    dates(column) {
      const week = dateRange('this_week');
      const month = dateRange('this_month');
      const monthEnd = month.to > week.to ? month.to : week.to;
      return {
        overdue: { preset: 'overdue' },
        this_week: { preset: 'custom', from: isoDayFromToday(0), to: week.to },
        rest_of_month: {
          preset: 'custom',
          from: nextDay(week.to),
          to: monthEnd,
        },
        later: { preset: 'custom', from: nextDay(monthEnd) },
      }[column];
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
            @click="openRow(row)"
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
              @click.stop="openRow(row, row.overdue ? 'overdue' : '')"
            >
              {{ amount(row, 'overdue') }}
            </td>
            <td
              class="py-1.5 pr-3 text-right"
              @click.stop="openRow(row, row.this_week ? 'this_week' : '')"
            >
              {{ amount(row, 'this_week') }}
            </td>
            <td
              class="py-1.5 pr-3 text-right"
              @click.stop="
                openRow(row, row.rest_of_month ? 'rest_of_month' : '')
              "
            >
              {{ amount(row, 'rest_of_month') }}
            </td>
            <td
              class="py-1.5 pr-3 text-right"
              @click.stop="openRow(row, row.later ? 'later' : '')"
            >
              {{ amount(row, 'later') }}
            </td>
            <td class="py-1.5 pr-3 text-right text-slate-500">
              {{ amount(row, 'probable') }}
            </td>
            <td class="py-1.5 text-right">{{ percent(row) }}</td>
          </tr>
          <tr
            v-for="total in totals"
            :key="`total-${total.currency}`"
            class="font-semibold border-t-2 cursor-pointer border-slate-100 dark:border-slate-600 hover:bg-slate-25 dark:hover:bg-slate-700/40"
            :title="t('OPEN_LIST')"
            @click="openRow(total)"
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
              @click.stop="openRow(total, total.overdue ? 'overdue' : '')"
            >
              {{ amount(total, 'overdue') }}
            </td>
            <td
              class="py-1.5 pr-3 text-right"
              @click.stop="openRow(total, total.this_week ? 'this_week' : '')"
            >
              {{ amount(total, 'this_week') }}
            </td>
            <td
              class="py-1.5 pr-3 text-right"
              @click.stop="
                openRow(total, total.rest_of_month ? 'rest_of_month' : '')
              "
            >
              {{ amount(total, 'rest_of_month') }}
            </td>
            <td
              class="py-1.5 pr-3 text-right"
              @click.stop="openRow(total, total.later ? 'later' : '')"
            >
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
