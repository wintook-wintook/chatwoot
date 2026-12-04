<!--
  Ventas › Control de viáticos (capacidad travel_expenses, 2026-12-01). Una sola opción con pestañas:
    · Registro: «Registrar gasto» y la lista (el vendedor ve lo suyo; capturista y quien aprueba, todo).
    · Por revisar: aprobar o rechazar (con motivo), uno o varios. Quien aprueba.
    · Reembolsos y saldos: lo aprobado sin anticipo por persona («Pagar») y los anticipos abiertos con su saldo
      («Cerrar viaje»); «Dar anticipo». Quien aprueba.
    · Reportes: por persona (gasto contra lo vendido), por tipo y por camión. Capturista y quien aprueba.
  Los choferes no son usuarios: son contactos de tu empresa (Ajustes › Tu empresa › Uso interno).
-->
<script>
import { useAlert } from 'dashboard/composables';
import TravelExpensesAPI from 'dashboard/api/travelExpenses';
import ExpenseForm from './ExpenseForm.vue';
import { localDateISO } from 'dashboard/helper/localDate';

const T = 'TRAVEL_EXPENSES';
const monthStart = () => {
  const d = new Date();
  return localDateISO(new Date(d.getFullYear(), d.getMonth(), 1));
};
const today = () => localDateISO();

export default {
  name: 'TravelExpenses',
  components: { ExpenseForm },
  data() {
    return {
      tab: 'registro',
      expenses: [],
      total: 0,
      canCapture: false,
      canApprove: false,
      people: { users: [], drivers: [] },
      showForm: false,
      selected: [],
      balances: { to_reimburse: [], advances: [] },
      report: null,
      from: monthStart(),
      to: today(),
      advance: null, // formulario de anticipo
      loading: false,
    };
  },
  computed: {
    tabs() {
      const list = ['registro'];
      if (this.canApprove) list.push('revisar', 'reembolsos');
      if (this.canApprove || this.canCapture) list.push('reportes');
      return list;
    },
    pending() {
      return this.expenses.filter(e => e.status === 'pending');
    },
  },
  mounted() {
    this.loadPeople();
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    tabLabel(key) {
      const label = this.t(`TABS.${key}`);
      return key === 'revisar' && this.pending.length
        ? `${label} (${this.pending.length})`
        : label;
    },
    categoryLine(e) {
      const name = this.t(`CATEGORIES.${e.category}`);
      return e.invoice ? `${name} · ${this.t('INVOICE')}` : name;
    },
    statusLine(e) {
      const name = this.t(`STATUS.${e.status}`);
      return e.advance_id ? `${name} · ${this.t('WITH_ADVANCE')}` : name;
    },
    money(value) {
      return Number(value || 0).toLocaleString(undefined, {
        style: 'currency',
        currency: 'MXN',
      });
    },
    async loadPeople() {
      try {
        const { data } = await TravelExpensesAPI.people();
        this.people = data;
      } catch (e) {
        this.people = { users: [], drivers: [] };
      }
    },
    async load() {
      this.loading = true;
      try {
        const { data } = await TravelExpensesAPI.list({
          from: this.from,
          to: this.to,
        });
        this.expenses = data.expenses;
        this.total = data.total;
        this.canCapture = data.can_capture;
        this.canApprove = data.can_approve;
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('ERROR'));
      } finally {
        this.loading = false;
      }
    },
    setTab(key) {
      this.tab = key;
      if (key === 'reembolsos') this.loadBalances();
      if (key === 'reportes') this.loadReport();
      if (key === 'revisar') this.selected = [];
    },
    onSaved() {
      this.showForm = false;
      this.load();
    },
    async remove(expense) {
      await TravelExpensesAPI.remove(expense.id);
      this.load();
    },
    async review(decision) {
      let reason;
      if (decision === 'reject') {
        // eslint-disable-next-line no-alert
        reason = window.prompt(this.t('REVIEW.REASON'));
        if (!reason) return;
      }
      try {
        await TravelExpensesAPI.review(this.selected, decision, reason);
        this.selected = [];
        this.load();
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('ERROR'));
      }
    },
    async loadBalances() {
      const { data } = await TravelExpensesAPI.balances();
      this.balances = data;
    },
    async pay(row) {
      const person = row.user_id
        ? { user_id: row.user_id }
        : { contact_id: row.contact_id };
      const { data } = await TravelExpensesAPI.reimburse(person);
      this.balances = data;
      useAlert(this.t('BALANCES.PAID', { name: row.person }));
      this.load();
    },
    async settle(advance) {
      const { data } = await TravelExpensesAPI.settle(advance.id);
      this.balances = data;
      this.load();
    },
    startAdvance() {
      this.advance = {
        person: '',
        amount: '',
        purpose: '',
        starts_on: today(),
        ends_on: today(),
      };
    },
    async saveAdvance() {
      const a = this.advance;
      const [kind, id] = a.person.split(':');
      try {
        await TravelExpensesAPI.advance({
          [kind === 'u' ? 'user_id' : 'contact_id']: id,
          amount: a.amount,
          purpose: a.purpose,
          starts_on: a.starts_on,
          ends_on: a.ends_on,
        });
        this.advance = null;
        this.loadBalances();
        this.load();
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('ERROR'));
      }
    },
    async loadReport() {
      const { data } = await TravelExpensesAPI.report({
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
    <div class="flex flex-col w-full max-w-6xl gap-4 mx-auto">
      <header class="flex flex-wrap items-end justify-between gap-3">
        <div>
          <h1
            class="m-0 text-xl font-semibold text-slate-900 dark:text-slate-25"
          >
            {{ t('TITLE') }}
          </h1>
          <p class="m-0 mt-1 text-sm text-slate-500 dark:text-slate-400">
            {{ t('SUBTITLE') }}
          </p>
        </div>
        <div class="flex items-end gap-2 text-xs text-slate-500">
          <label>
            {{ t('FROM') }}
            <input
              v-model="from"
              type="date"
              class="!mb-0 !h-8"
              @change="load"
            />
          </label>
          <label>
            {{ t('TO') }}
            <input v-model="to" type="date" class="!mb-0 !h-8" @change="load" />
          </label>
        </div>
      </header>

      <nav class="flex gap-1 border-b border-slate-100 dark:border-slate-700">
        <button
          v-for="key in tabs"
          :key="key"
          type="button"
          class="px-3 py-2 -mb-px text-sm bg-transparent rounded-none !border-x-0 !border-t-0 border-b-2"
          :class="
            tab === key
              ? 'border-woot-500 text-woot-600 font-medium'
              : 'border-transparent text-slate-500'
          "
          :data-test="`expenses-tab-${key}`"
          @click="setTab(key)"
        >
          {{ tabLabel(key) }}
        </button>
      </nav>

      <!-- Registro -->
      <section v-if="tab === 'registro'" class="flex flex-col gap-3">
        <div class="flex items-center justify-between">
          <span class="text-sm text-slate-600 dark:text-slate-300">
            {{ t('TOTAL', { total: money(total) }) }}
          </span>
          <woot-button
            v-if="!showForm"
            size="small"
            icon="add"
            @click="showForm = true"
          >
            {{ t('REGISTER') }}
          </woot-button>
        </div>
        <ExpenseForm
          v-if="showForm"
          :people="people"
          @saved="onSaved"
          @close="showForm = false"
        />
        <p
          v-if="!loading && !expenses.length"
          class="m-0 text-sm text-slate-500"
        >
          {{ t('EMPTY') }}
        </p>
        <table
          v-else
          class="w-full text-sm bg-white rounded-lg dark:bg-slate-800"
        >
          <thead>
            <tr class="text-xs text-left text-slate-500">
              <th class="px-3 py-2">{{ t('COLS.DATE') }}</th>
              <th class="px-3 py-2">{{ t('COLS.PERSON') }}</th>
              <th class="px-3 py-2">{{ t('COLS.CATEGORY') }}</th>
              <th class="px-3 py-2 text-right">{{ t('COLS.AMOUNT') }}</th>
              <th class="px-3 py-2">{{ t('COLS.STATUS') }}</th>
              <th class="px-3 py-2" />
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="e in expenses"
              :key="e.id"
              class="border-t border-slate-100 dark:border-slate-700"
            >
              <td class="px-3 py-2 whitespace-nowrap">{{ e.spent_on }}</td>
              <td class="px-3 py-2">{{ e.person }}</td>
              <td class="px-3 py-2">
                {{ categoryLine(e) }}
                <p v-if="e.note" class="m-0 text-xs text-slate-500">
                  {{ e.note }}
                </p>
              </td>
              <td class="px-3 py-2 text-right tabular-nums">
                {{ money(e.amount) }}
              </td>
              <td class="px-3 py-2">
                {{ statusLine(e) }}
                <p v-if="e.reject_reason" class="m-0 text-xs text-red-600">
                  {{ e.reject_reason }}
                </p>
              </td>
              <td class="px-3 py-2 text-right whitespace-nowrap">
                <a
                  v-if="e.receipt_url"
                  :href="e.receipt_url"
                  target="_blank"
                  rel="noopener noreferrer"
                  class="text-woot-600"
                >
                  {{ t('RECEIPT') }}
                </a>
                <woot-button
                  v-if="e.status === 'pending'"
                  size="tiny"
                  variant="clear"
                  color-scheme="alert"
                  icon="delete"
                  @click="remove(e)"
                />
              </td>
            </tr>
          </tbody>
        </table>
      </section>

      <!-- Por revisar -->
      <section v-else-if="tab === 'revisar'" class="flex flex-col gap-3">
        <div class="flex items-center gap-2">
          <woot-button
            size="small"
            :disabled="!selected.length"
            @click="review('approve')"
          >
            {{ t('REVIEW.APPROVE', { n: selected.length }) }}
          </woot-button>
          <woot-button
            size="small"
            variant="smooth"
            color-scheme="alert"
            :disabled="!selected.length"
            @click="review('reject')"
          >
            {{ t('REVIEW.REJECT') }}
          </woot-button>
        </div>
        <p v-if="!pending.length" class="m-0 text-sm text-slate-500">
          {{ t('REVIEW.EMPTY') }}
        </p>
        <label
          v-for="e in pending"
          :key="e.id"
          class="flex items-center gap-3 px-3 py-2 text-sm bg-white rounded-lg dark:bg-slate-800"
        >
          <input v-model="selected" type="checkbox" :value="e.id" />
          <span class="w-24 whitespace-nowrap">{{ e.spent_on }}</span>
          <span class="flex-1">
            {{ `${e.person} · ${t(`CATEGORIES.${e.category}`)}` }}
          </span>
          <span class="tabular-nums">{{ money(e.amount) }}</span>
          <a
            v-if="e.receipt_url"
            :href="e.receipt_url"
            target="_blank"
            rel="noopener noreferrer"
            class="text-woot-600"
          >
            {{ t('RECEIPT') }}
          </a>
        </label>
      </section>

      <!-- Reembolsos y saldos -->
      <section v-else-if="tab === 'reembolsos'" class="flex flex-col gap-4">
        <div>
          <h3 class="m-0 mb-2 text-sm font-semibold">
            {{ t('BALANCES.TO_REIMBURSE') }}
          </h3>
          <p
            v-if="!balances.to_reimburse.length"
            class="m-0 text-sm text-slate-500"
          >
            {{ t('BALANCES.NONE') }}
          </p>
          <div
            v-for="row in balances.to_reimburse"
            :key="`${row.user_id}-${row.contact_id}`"
            class="flex items-center gap-3 px-3 py-2 text-sm bg-white rounded-lg dark:bg-slate-800"
          >
            <span class="flex-1">{{ row.person }}</span>
            <span class="tabular-nums">{{ money(row.to_reimburse) }}</span>
            <woot-button size="tiny" @click="pay(row)">
              {{ t('BALANCES.PAY') }}
            </woot-button>
          </div>
        </div>
        <div>
          <div class="flex items-center justify-between mb-2">
            <h3 class="m-0 text-sm font-semibold">{{ t('ADVANCES.TITLE') }}</h3>
            <woot-button
              v-if="!advance"
              size="tiny"
              variant="smooth"
              icon="add"
              @click="startAdvance"
            >
              {{ t('ADVANCES.NEW') }}
            </woot-button>
          </div>
          <form
            v-if="advance"
            class="grid gap-2 p-3 mb-2 bg-white border rounded-lg sm:grid-cols-5 dark:bg-slate-800 border-slate-100"
            @submit.prevent="saveAdvance"
          >
            <select v-model="advance.person" class="!mb-0">
              <option value="" disabled>{{ t('FORM.PERSON') }}</option>
              <option
                v-for="u in people.users"
                :key="`u${u.user_id}`"
                :value="`u:${u.user_id}`"
              >
                {{ u.name }}
              </option>
              <option
                v-for="d in people.drivers"
                :key="`c${d.contact_id}`"
                :value="`c:${d.contact_id}`"
              >
                {{ d.name }}
              </option>
            </select>
            <input
              v-model="advance.amount"
              type="number"
              min="0"
              class="!mb-0"
              :placeholder="t('FORM.AMOUNT')"
            />
            <input
              v-model="advance.purpose"
              type="text"
              class="!mb-0"
              :placeholder="t('ADVANCES.PURPOSE')"
            />
            <input v-model="advance.starts_on" type="date" class="!mb-0" />
            <input v-model="advance.ends_on" type="date" class="!mb-0" />
            <div class="flex justify-end gap-2 sm:col-span-5">
              <woot-button
                type="button"
                size="small"
                variant="clear"
                color-scheme="secondary"
                @click="advance = null"
              >
                {{ t('CANCEL') }}
              </woot-button>
              <woot-button type="submit" size="small">
                {{ t('ADVANCES.SAVE') }}
              </woot-button>
            </div>
          </form>
          <p
            v-if="!balances.advances.length && !advance"
            class="m-0 text-sm text-slate-500"
          >
            {{ t('ADVANCES.NONE') }}
          </p>
          <div
            v-for="a in balances.advances"
            :key="a.id"
            class="flex flex-wrap items-center gap-3 px-3 py-2 text-sm bg-white rounded-lg dark:bg-slate-800"
          >
            <span class="flex-1">
              {{ `${a.person} · ${a.purpose}` }}
              <p class="m-0 text-xs text-slate-500">
                {{ `${a.starts_on} – ${a.ends_on}` }}
              </p>
            </span>
            <span class="text-xs text-slate-500">
              {{
                t('ADVANCES.LINE', {
                  amount: money(a.amount),
                  spent: money(a.spent),
                })
              }}
            </span>
            <span
              class="font-medium tabular-nums"
              :class="a.balance >= 0 ? 'text-green-700' : 'text-red-600'"
            >
              {{
                a.balance >= 0
                  ? t('ADVANCES.RETURNS', { amount: money(a.balance) })
                  : t('ADVANCES.OWED', { amount: money(-a.balance) })
              }}
            </span>
            <woot-button size="tiny" variant="smooth" @click="settle(a)">
              {{ t('ADVANCES.SETTLE') }}
            </woot-button>
          </div>
        </div>
      </section>

      <!-- Reportes -->
      <section
        v-else-if="tab === 'reportes' && report"
        class="grid gap-4 md:grid-cols-2"
      >
        <div class="p-4 bg-white rounded-lg dark:bg-slate-800 md:col-span-2">
          <span class="text-sm text-slate-500">{{ t('REPORT.TOTAL') }}</span>
          <p class="m-0 text-2xl font-semibold">{{ money(report.total) }}</p>
        </div>
        <div class="p-4 bg-white rounded-lg dark:bg-slate-800">
          <h3 class="m-0 mb-2 text-sm font-semibold">
            {{ t('REPORT.BY_PERSON') }}
          </h3>
          <div
            v-for="r in report.by_person"
            :key="`${r.user_id}-${r.contact_id}`"
            class="flex gap-2 py-1 text-sm"
          >
            <span class="flex-1">{{ r.person }}</span>
            <span class="tabular-nums">{{ money(r.spent) }}</span>
            <span v-if="r.won !== null" class="text-xs text-slate-500">
              {{ t('REPORT.WON', { amount: money(r.won) }) }}
            </span>
          </div>
        </div>
        <div class="p-4 bg-white rounded-lg dark:bg-slate-800">
          <h3 class="m-0 mb-2 text-sm font-semibold">
            {{ t('REPORT.BY_CATEGORY') }}
          </h3>
          <div
            v-for="(amount, key) in report.by_category"
            :key="key"
            class="flex gap-2 py-1 text-sm"
          >
            <span class="flex-1">{{ t(`CATEGORIES.${key}`) }}</span>
            <span class="tabular-nums">{{ money(amount) }}</span>
          </div>
        </div>
        <div
          v-if="report.by_asset.length"
          class="p-4 bg-white rounded-lg dark:bg-slate-800"
        >
          <h3 class="m-0 mb-2 text-sm font-semibold">
            {{ t('REPORT.BY_ASSET') }}
          </h3>
          <div
            v-for="r in report.by_asset"
            :key="r.asset"
            class="flex gap-2 py-1 text-sm"
          >
            <span class="flex-1">{{ r.asset }}</span>
            <span class="tabular-nums">{{ money(r.spent) }}</span>
          </div>
        </div>
      </section>
    </div>
  </div>
</template>
