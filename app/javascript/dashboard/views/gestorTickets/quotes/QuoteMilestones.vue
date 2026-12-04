<!--
  Plan-Organizador-Sectores F1.6 (C-HITOS) — «Esquema de cobro» de una cotización: anticipo, avances y finiquito con %
  o monto y cuándo vence (al aceptar, en una fecha o según avance). Al vencer se le avisa al cliente con la liga de su
  cotización y entra a Cobranza. Los que ya vencieron o se pagaron no se cambian.
-->
<script>
import { useAlert } from 'dashboard/composables';
import QuoteMilestonesAPI from 'dashboard/api/quoteMilestones';
import { formatMoney } from 'dashboard/helper/caseCommercial';

const DUE_KINDS = ['on_accept', 'on_date', 'manual'];

export default {
  name: 'QuoteMilestones',
  props: {
    quoteId: { type: Number, required: true },
  },
  data() {
    return {
      rows: [],
      total: 0,
      currency: 'MXN',
      status: 'draft',
      templates: [],
      loading: true,
      saving: false,
      dueKinds: DUE_KINDS,
    };
  },
  computed: {
    editable() {
      return !['lost', 'cancelled'].includes(this.status);
    },
    won() {
      return this.status === 'won';
    },
    assigned() {
      return this.rows.reduce((sum, row) => sum + this.amountOf(row), 0);
    },
    difference() {
      return Math.round((this.total - this.assigned) * 100) / 100;
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`QUOTE_MILESTONES.${key}`, params);
    },
    money(value) {
      return formatMoney(value, this.currency);
    },
    amountOf(row) {
      if (
        row.percent !== '' &&
        row.percent !== null &&
        row.percent !== undefined
      ) {
        return (this.total * Number(row.percent)) / 100;
      }
      return Number(row.amount) || 0;
    },
    locked(row) {
      return row.status === 'due' || row.status === 'paid';
    },
    apply(data) {
      this.rows = data.milestones.map(m => ({
        ...m,
        percent: m.percent === null ? '' : m.percent,
        due_on: m.due_on || '',
      }));
      this.total = data.total;
      this.currency = data.currency;
      this.status = data.status;
      this.templates = data.templates;
    },
    async load() {
      try {
        const { data } = await QuoteMilestonesAPI.list(this.quoteId);
        this.apply(data);
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      } finally {
        this.loading = false;
      }
    },
    async run(call, message) {
      this.saving = true;
      try {
        const { data } = await call();
        this.apply(data);
        if (message) useAlert(message);
      } catch (e) {
        useAlert(
          (e.response && e.response.data && e.response.data.error) ||
            this.t('SAVE_ERROR')
        );
      } finally {
        this.saving = false;
      }
    },
    useTemplate(key) {
      this.run(
        () => QuoteMilestonesAPI.save(this.quoteId, { template: key }),
        this.t('SAVED')
      );
    },
    addRow() {
      this.rows.push({
        label: '',
        percent: '',
        amount: '',
        due_kind: 'manual',
        due_on: '',
        status: 'pending',
      });
    },
    removeRow(index) {
      this.rows.splice(index, 1);
    },
    save() {
      const milestones = this.rows.map(row => ({
        id: row.id,
        label: row.label,
        percent: row.percent === '' ? null : row.percent,
        amount: row.percent === '' ? row.amount : null,
        due_kind: row.due_kind,
        due_on: row.due_on || null,
      }));
      this.run(
        () => QuoteMilestonesAPI.save(this.quoteId, { milestones }),
        this.t('SAVED')
      );
    },
    due(row) {
      this.run(
        () => QuoteMilestonesAPI.due(this.quoteId, row.id),
        this.t('DUE_DONE')
      );
    },
    pay(row) {
      this.run(
        () => QuoteMilestonesAPI.pay(this.quoteId, row.id),
        this.t('PAID_DONE')
      );
    },
  },
};
</script>

<template>
  <section
    class="flex flex-col gap-3 p-4 mb-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
    data-test="quote-milestones"
  >
    <div class="flex flex-wrap items-center justify-between gap-2">
      <div>
        <h3 class="m-0 text-sm font-semibold">{{ t('TITLE') }}</h3>
        <p class="m-0 text-xs text-slate-500">{{ t('HINT') }}</p>
      </div>
      <div v-if="editable" class="flex gap-2">
        <woot-button
          v-for="key in templates"
          :key="key"
          size="tiny"
          variant="smooth"
          :disabled="saving"
          @click="useTemplate(key)"
        >
          {{ t(`TEMPLATES.${key}`) }}
        </woot-button>
      </div>
    </div>
    <p v-if="loading" class="m-0 text-sm text-slate-500">{{ t('LOADING') }}</p>
    <template v-else>
      <p v-if="!rows.length" class="m-0 text-sm text-slate-500">
        {{ t('EMPTY') }}
      </p>
      <div
        v-for="(row, index) in rows"
        :key="row.id || `new-${index}`"
        class="grid items-center grid-cols-2 gap-2 sm:grid-cols-12"
      >
        <input
          v-model="row.label"
          class="!mb-0 sm:col-span-3"
          :placeholder="t('LABEL')"
          :disabled="locked(row) || !editable"
          maxlength="120"
        />
        <input
          v-model="row.percent"
          type="number"
          min="0"
          max="100"
          step="0.01"
          class="!mb-0 sm:col-span-1"
          placeholder="%"
          :disabled="locked(row) || !editable"
        />
        <input
          v-if="row.percent === ''"
          v-model="row.amount"
          type="number"
          min="0"
          step="0.01"
          class="!mb-0 sm:col-span-2"
          :placeholder="t('AMOUNT')"
          :disabled="locked(row) || !editable"
        />
        <span v-else class="text-sm sm:col-span-2">
          {{ money(amountOf(row)) }}
        </span>
        <select
          v-model="row.due_kind"
          class="!mb-0 sm:col-span-2"
          :disabled="locked(row) || !editable"
        >
          <option v-for="kind in dueKinds" :key="kind" :value="kind">
            {{ t(`DUE_KINDS.${kind}`) }}
          </option>
        </select>
        <input
          v-if="row.due_kind === 'on_date'"
          v-model="row.due_on"
          type="date"
          class="!mb-0 sm:col-span-2"
          :disabled="locked(row) || !editable"
        />
        <span v-else class="sm:col-span-2" />
        <div class="flex items-center justify-end gap-1 sm:col-span-2">
          <span
            class="px-2 py-0.5 text-xs rounded"
            :class="{
              'bg-slate-100 text-slate-600': row.status === 'pending',
              'bg-amber-100 text-amber-800': row.status === 'due',
              'bg-green-100 text-green-800': row.status === 'paid',
            }"
          >
            {{ t(`STATUS.${row.status}`) }}
          </span>
          <woot-button
            v-if="won && row.id && row.status === 'pending'"
            size="tiny"
            variant="smooth"
            :disabled="saving"
            @click="due(row)"
          >
            {{ t('DUE_NOW') }}
          </woot-button>
          <woot-button
            v-if="row.status === 'due'"
            size="tiny"
            :disabled="saving"
            @click="pay(row)"
          >
            {{ t('PAY') }}
          </woot-button>
          <woot-button
            v-if="!locked(row) && editable"
            size="tiny"
            variant="clear"
            color-scheme="alert"
            icon="dismiss"
            :disabled="saving"
            @click="removeRow(index)"
          />
        </div>
      </div>
      <p
        v-if="rows.length && Math.abs(difference) >= 0.01"
        class="m-0 text-xs text-amber-700"
      >
        {{ t('DIFFERENCE', { amount: money(difference) }) }}
      </p>
      <div v-if="editable" class="flex gap-2">
        <woot-button
          size="small"
          variant="smooth"
          :disabled="saving"
          @click="addRow"
        >
          {{ t('ADD') }}
        </woot-button>
        <woot-button
          size="small"
          :is-loading="saving"
          data-test="milestones-save"
          @click="save"
        >
          {{ t('SAVE') }}
        </woot-button>
      </div>
    </template>
  </section>
</template>
