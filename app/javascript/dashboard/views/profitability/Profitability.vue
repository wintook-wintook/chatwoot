<!--
  Informes › Rentabilidad (Plan-Organizador-Sectores F2 · C-RENTAB): lo que deja cada cliente en el rango de meses.
  Ingreso = contratos llevados al mes + lo cobrable de sus horas; costo = horas dedicadas × costo por hora (lo pone
  el Administrador aquí). Se ordena por cualquier columna; los que dejan pérdida van en rojo.
-->
<script>
import { useAlert } from 'dashboard/composables';
import ClientPaymentsAPI from 'dashboard/api/clientPayments';
import { money } from '../clientPayments/PaymentItem.vue';

const T = 'PROFITABILITY';
const COLUMNS = [
  'contracts',
  'billable',
  'income',
  'hours',
  'cost',
  'margin',
  'margin_pct',
];
const thisMonth = () => new Date().toISOString().slice(0, 7);

export default {
  name: 'Profitability',
  data() {
    return {
      from: thisMonth(),
      to: thisMonth(),
      report: null,
      loading: true,
      sortBy: 'margin',
      asc: true,
      cost: '',
      savingCost: false,
    };
  },
  computed: {
    columns() {
      return COLUMNS;
    },
    rows() {
      const rows = this.report ? [...this.report.rows] : [];
      const key = this.sortBy;
      const value = row => (row[key] === null ? -Infinity : row[key]);
      return rows.sort((a, b) =>
        this.asc ? value(a) - value(b) : value(b) - value(a)
      );
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    money(value) {
      return money(value, this.report ? this.report.currency : 'MXN');
    },
    cell(row, key) {
      if (key === 'hours') return row.hours;
      if (key === 'margin_pct')
        return row.margin_pct === null ? '—' : `${row.margin_pct} %`;
      return this.money(row[key]);
    },
    clientName(row) {
      return (
        (row.organization && row.organization.name) ||
        (row.contact && row.contact.name) ||
        '—'
      );
    },
    sort(key) {
      if (this.sortBy === key) this.asc = !this.asc;
      else {
        this.sortBy = key;
        this.asc = key === 'margin' || key === 'margin_pct';
      }
    },
    async load() {
      this.loading = true;
      try {
        const { data } = await ClientPaymentsAPI.profitability({
          from: this.from,
          to: this.to,
        });
        this.report = data;
        this.cost = String(data.hourly_cost);
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      } finally {
        this.loading = false;
      }
    },
    async saveCost() {
      this.savingCost = true;
      try {
        await ClientPaymentsAPI.saveHourlyCost(this.cost);
        useAlert(this.t('COST_SAVED'));
        this.load();
      } catch (e) {
        useAlert(this.t('SAVE_ERROR'));
      } finally {
        this.savingCost = false;
      }
    },
  },
};
</script>

<template>
  <div class="flex flex-col w-full h-full p-6 overflow-y-auto">
    <header class="mb-4">
      <h1 class="m-0 text-xl font-semibold text-slate-900 dark:text-slate-25">
        {{ t('TITLE') }}
      </h1>
      <p class="m-0 mt-1 text-sm text-slate-500 dark:text-slate-400">
        {{ t('SUBTITLE') }}
      </p>
    </header>

    <div class="flex flex-wrap items-end gap-3 mb-4">
      <label class="text-xs">
        {{ t('FROM') }}
        <input v-model="from" type="month" class="!mb-0" @change="load" />
      </label>
      <label class="text-xs">
        {{ t('TO') }}
        <input v-model="to" type="month" class="!mb-0" @change="load" />
      </label>
      <div v-if="report" class="flex items-end gap-2">
        <label class="text-xs">
          {{ t('HOURLY_COST') }}
          <input
            v-model="cost"
            type="number"
            min="0"
            step="0.01"
            class="!mb-0 w-32"
            :disabled="!report.can_edit_cost"
          />
        </label>
        <woot-button
          v-if="report.can_edit_cost"
          size="small"
          variant="smooth"
          :is-loading="savingCost"
          @click="saveCost"
        >
          {{ t('SAVE_COST') }}
        </woot-button>
      </div>
    </div>
    <p
      v-if="report && !report.hourly_cost"
      class="p-3 mb-4 text-sm rounded-md bg-amber-50 text-amber-800"
    >
      {{ t('NO_COST') }}
    </p>

    <p v-if="loading" class="m-0 text-sm text-slate-500">{{ t('LOADING') }}</p>
    <template v-else-if="report">
      <div class="grid gap-3 mb-4 sm:grid-cols-4">
        <div
          class="p-3 border rounded-lg border-slate-200 dark:border-slate-700"
        >
          <p class="m-0 text-xs text-slate-500">{{ t('COLUMNS.income') }}</p>
          <p class="m-0 text-lg font-semibold">
            {{ money(report.totals.income) }}
          </p>
        </div>
        <div
          class="p-3 border rounded-lg border-slate-200 dark:border-slate-700"
        >
          <p class="m-0 text-xs text-slate-500">{{ t('COLUMNS.cost') }}</p>
          <p class="m-0 text-lg font-semibold">
            {{ money(report.totals.cost) }}
          </p>
        </div>
        <div
          class="p-3 border rounded-lg border-slate-200 dark:border-slate-700"
        >
          <p class="m-0 text-xs text-slate-500">{{ t('COLUMNS.margin') }}</p>
          <p
            class="m-0 text-lg font-semibold"
            :class="report.totals.margin < 0 ? 'text-red-700' : ''"
          >
            {{ money(report.totals.margin) }}
            <span
              v-if="report.totals.margin_pct !== null"
              class="text-sm text-slate-500"
            >
              ({{ report.totals.margin_pct }} %)
            </span>
          </p>
        </div>
        <div
          class="p-3 border rounded-lg border-slate-200 dark:border-slate-700"
        >
          <p class="m-0 text-xs text-slate-500">{{ t('LOSSES') }}</p>
          <p
            class="m-0 text-lg font-semibold"
            :class="report.totals.losses ? 'text-red-700' : ''"
          >
            {{ report.totals.losses }}
          </p>
        </div>
      </div>

      <p v-if="!rows.length" class="m-0 text-sm text-slate-500">
        {{ t('EMPTY') }}
      </p>
      <div v-else class="overflow-x-auto">
        <table class="w-full text-sm" data-test="profitability-table">
          <thead>
            <tr class="text-left text-xs text-slate-500">
              <th class="py-2 pr-3">{{ t('CLIENT') }}</th>
              <th
                v-for="key in columns"
                :key="key"
                class="py-2 pr-3 text-right cursor-pointer select-none"
                @click="sort(key)"
              >
                {{ t(`COLUMNS.${key}`) }}
                <span v-if="sortBy === key">{{ asc ? '▲' : '▼' }}</span>
              </th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="row in rows"
              :key="row.key"
              class="border-t border-slate-100 dark:border-slate-700"
              :class="row.loss ? 'bg-red-50 dark:bg-red-900/20' : ''"
            >
              <td class="py-2 pr-3">
                {{ clientName(row) }}
                <span v-if="row.loss" class="ml-1 text-xs text-red-700">
                  {{ t('LOSS') }}
                </span>
              </td>
              <td
                v-for="key in columns"
                :key="key"
                class="py-2 pr-3 text-right"
                :class="
                  key === 'margin' && row.loss ? 'text-red-700 font-medium' : ''
                "
              >
                {{ cell(row, key) }}
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <p class="m-0 mt-3 text-xs text-slate-500">{{ t('HOW') }}</p>
    </template>
  </div>
</template>
