<!--
  Ventas › Horas por cobrar (Plan-Organizador-Sectores F1.3, capacidad «Horas cobrables»): lo cobrable de un mes por
  cliente (horas × su tarifa), con el desglose por caso, y «Crear cotización» que arma la cotización borrador del
  cliente. La tarifa por omisión es el precio de un producto del Catálogo (lo elige el Administrador aquí); cada
  organización puede tener la suya (su ficha › Tarifa por hora).
-->
<script>
import { format } from 'date-fns';
import { useAlert } from 'dashboard/composables';
import BillableHoursAPI from 'dashboard/api/billableHours';
import { money } from '../collections/money';

const T = 'BILLABLE_HOURS';

export default {
  name: 'BillableHours',
  data() {
    return {
      month: format(new Date(), 'yyyy-MM'),
      rows: [],
      totals: { hours: 0, amount: 0 },
      item: null,
      items: [],
      canConfigure: false,
      itemId: '',
      loading: true,
      busy: null,
      open: null,
    };
  },
  watch: {
    month: 'load',
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    money(amount, currency) {
      return money(amount, currency);
    },
    hours(minutes) {
      return (Number(minutes || 0) / 60).toFixed(2);
    },
    clientName(row) {
      return (row.organization || row.contact || {}).name || '';
    },
    async load() {
      this.loading = true;
      try {
        const { data } = await BillableHoursAPI.list(this.month);
        this.rows = data.rows;
        this.totals = data.totals;
        this.item = data.item;
        this.items = data.items;
        this.canConfigure = data.can_configure;
        this.itemId = data.item ? data.item.id : '';
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      } finally {
        this.loading = false;
      }
    },
    async saveItem() {
      try {
        const { data } = await BillableHoursAPI.settings(this.itemId);
        this.item = data.item;
        useAlert(this.t('RATE_SAVED'));
        this.load();
      } catch (e) {
        useAlert(this.t('SAVE_ERROR'));
      }
    },
    async makeQuote(row) {
      this.busy = row.key;
      const client = row.organization
        ? { organization_id: row.organization.id }
        : { contact_id: row.contact.id };
      try {
        const { data } = await BillableHoursAPI.quote(this.month, client);
        this.$router.push({
          name: 'gestorTickets_quote',
          params: {
            accountId: this.$route.params.accountId,
            id: data.quote_id,
          },
        });
      } catch (e) {
        useAlert(
          (e.response && e.response.data && e.response.data.error) ||
            this.t('QUOTE_ERROR')
        );
      } finally {
        this.busy = null;
      }
    },
  },
};
</script>

<template>
  <div class="flex flex-col w-full h-full min-h-0 p-4 overflow-y-auto">
    <div class="flex items-start gap-2 mb-4">
      <woot-sidemenu-icon />
      <div class="flex-1">
        <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
          {{ t('TITLE') }}
        </h1>
        <p class="m-0 mt-1 text-sm text-slate-600 dark:text-slate-400">
          {{ t('SUBTITLE') }}
        </p>
      </div>
      <input
        v-model="month"
        type="month"
        class="!mb-0 !w-44"
        data-test="billable-month"
      />
    </div>

    <div
      class="flex flex-wrap items-end gap-3 p-3 mb-4 border rounded-lg border-slate-200 dark:border-slate-700"
    >
      <div class="flex flex-col">
        <span class="text-xs uppercase text-slate-400">{{
          t('TOTAL_HOURS')
        }}</span>
        <span class="text-lg font-semibold tabular-nums">
          {{ t('HOURS_VALUE', { hours: totals.hours }) }}
        </span>
      </div>
      <div class="flex flex-col">
        <span class="text-xs uppercase text-slate-400">{{
          t('TOTAL_AMOUNT')
        }}</span>
        <span class="text-lg font-semibold tabular-nums">{{
          money(totals.amount, item ? item.currency : 'MXN')
        }}</span>
      </div>
      <div class="flex flex-col flex-1 min-w-[16rem]">
        <span class="text-xs uppercase text-slate-400">{{ t('RATE') }}</span>
        <div v-if="canConfigure" class="flex gap-2">
          <select v-model="itemId" class="!mb-0" data-test="billable-item">
            <option value="">{{ t('RATE_NONE') }}</option>
            <option v-for="option in items" :key="option.id" :value="option.id">
              {{ option.name }} · {{ money(option.price, option.currency) }}
            </option>
          </select>
          <woot-button size="small" variant="smooth" @click="saveItem">
            {{ t('SAVE') }}
          </woot-button>
        </div>
        <span v-else class="text-sm">{{
          item
            ? `${item.name} · ${money(item.price, item.currency)}`
            : t('RATE_NONE')
        }}</span>
        <span class="text-xs text-slate-500">{{ t('RATE_HINT') }}</span>
      </div>
    </div>

    <p v-if="loading" class="text-sm text-slate-500">{{ t('LOADING') }}</p>
    <p v-else-if="!rows.length" class="text-sm text-slate-500">
      {{ t('EMPTY') }}
    </p>
    <table v-else class="w-full text-sm">
      <thead>
        <tr class="text-left text-xs uppercase text-slate-400">
          <th class="py-2">{{ t('CLIENT') }}</th>
          <th class="py-2 text-right">{{ t('HOURS') }}</th>
          <th class="py-2 text-right">{{ t('RATE_COL') }}</th>
          <th class="py-2 text-right">{{ t('AMOUNT') }}</th>
          <th class="py-2" />
        </tr>
      </thead>
      <tbody>
        <template v-for="row in rows">
          <tr
            :key="row.key"
            class="border-t border-slate-100 dark:border-slate-700"
            :data-test="`billable-row-${row.key}`"
          >
            <td class="py-2">
              <button
                type="button"
                class="text-left bg-transparent text-woot-600"
                @click="open = open === row.key ? null : row.key"
              >
                {{ clientName(row) }}
              </button>
            </td>
            <td class="py-2 text-right tabular-nums">{{ row.hours }}</td>
            <td class="py-2 text-right tabular-nums">
              {{ money(row.rate, row.currency) }}
              <span
                v-if="row.rate_source === 'client'"
                class="text-xs text-slate-500"
              >
                {{ t('CLIENT_RATE') }}
              </span>
            </td>
            <td class="py-2 text-right font-medium tabular-nums">
              {{ money(row.amount, row.currency) }}
            </td>
            <td class="py-2 text-right">
              <woot-button
                size="small"
                variant="smooth"
                :is-loading="busy === row.key"
                :disabled="!!busy"
                @click="makeQuote(row)"
              >
                {{ t('MAKE_QUOTE') }}
              </woot-button>
            </td>
          </tr>
          <tr v-if="open === row.key" :key="`${row.key}-detail`">
            <td
              colspan="5"
              class="pb-3 pl-4 text-xs text-slate-600 dark:text-slate-300"
            >
              <div v-for="line in row.cases" :key="line.id">
                {{
                  t('CASE_LINE', {
                    folio: line.folio,
                    title: line.title,
                    hours: hours(line.minutes),
                  })
                }}
              </div>
              <div v-if="row.activity_minutes">
                {{ t('ACTIVITY', { hours: hours(row.activity_minutes) }) }}
              </div>
            </td>
          </tr>
        </template>
      </tbody>
    </table>
  </div>
</template>
