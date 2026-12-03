<!--
  Cobranza › «Registrar pago»: lo que pagó el cliente de una cuenta que nació en Kontrolya (crédito de ruta o hito de
  cotización). El Excel de la cartera no las trae, así que se cierran aquí. Monto (todo o un abono), cómo pagó, cuándo,
  una nota y el comprobante (opcional). Con varias cuentas (al validar un comprobante), se elige cuál.
-->
<script>
import { useAlert } from 'dashboard/composables';
import CollectionsAPI from 'dashboard/api/collections';
import { money, shortDate } from './money';

const METHODS = ['transfer', 'cash', 'card', 'check', 'other'];

const today = () => {
  const d = new Date();
  const pad = n => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
};

export default {
  name: 'PayForm',
  props: {
    receivables: { type: Array, required: true },
    amount: { type: Number, default: null },
    submitLabel: { type: String, default: '' },
    // Antes de registrar (p. ej. validar el comprobante); si falla, no se registra.
    before: { type: Function, default: null },
  },
  emits: ['paid', 'cancel'],
  data() {
    const first = this.receivables[0];
    return {
      receivableId: first ? first.id : null,
      value: this.initialAmount(first),
      paymentMethod: 'transfer',
      paidOn: today(),
      note: '',
      receipt: null,
      busy: false,
    };
  },
  computed: {
    methods() {
      return METHODS;
    },
    current() {
      return this.receivables.find(r => r.id === this.receivableId);
    },
  },
  methods: {
    money,
    shortDate,
    t(key, params) {
      return this.$t(`COLLECTIONS.PAY.${key}`, params);
    },
    initialAmount(r) {
      if (!r) return '';
      const balance = Number(r.balance);
      return this.amount && this.amount < balance ? this.amount : balance;
    },
    pick() {
      this.value = this.initialAmount(this.current);
    },
    onFile(e) {
      this.receipt = e.target.files[0] || null;
    },
    async submit() {
      if (!this.current) return;
      this.busy = true;
      try {
        if (this.before) await this.before();
        const { data } = await CollectionsAPI.pay(this.current.id, {
          amount: this.value,
          paymentMethod: this.paymentMethod,
          paidOn: this.paidOn,
          note: this.note,
          receipt: this.receipt,
        });
        useAlert(
          data.receivable.status === 'paid'
            ? this.t('DONE_PAID')
            : this.t('DONE')
        );
        this.$emit('paid', data);
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('ERROR'));
      } finally {
        this.busy = false;
      }
    },
  },
};
</script>

<template>
  <form class="flex flex-col gap-2 text-sm" @submit.prevent="submit">
    <label v-if="receivables.length > 1">
      {{ t('ACCOUNT') }}
      <select v-model="receivableId" class="!mb-0" @change="pick">
        <option v-for="r in receivables" :key="r.id" :value="r.id">
          {{ r.folio }} · {{ money(r.balance, r.currency) }} ·
          {{ shortDate(r.due_on) }}
        </option>
      </select>
    </label>
    <p v-else-if="current" class="m-0 text-xs text-slate-500">
      {{
        t('ONE', {
          folio: current.folio,
          balance: money(current.balance, current.currency),
        })
      }}
    </p>
    <div class="grid grid-cols-2 gap-2">
      <label>
        {{ t('AMOUNT') }}
        <input
          v-model="value"
          type="number"
          step="0.01"
          min="0.01"
          :max="current ? current.balance : null"
          class="!mb-0"
          required
        />
      </label>
      <label>
        {{ t('METHOD') }}
        <select v-model="paymentMethod" class="!mb-0">
          <option v-for="m in methods" :key="m" :value="m">
            {{ t(`METHODS.${m}`) }}
          </option>
        </select>
      </label>
      <label>
        {{ t('DATE') }}
        <input v-model="paidOn" type="date" class="!mb-0" />
      </label>
      <label>
        {{ t('RECEIPT') }}
        <input
          type="file"
          accept="image/*,application/pdf"
          class="!mb-0"
          @change="onFile"
        />
      </label>
    </div>
    <label>
      {{ t('NOTE') }}
      <input
        v-model="note"
        type="text"
        maxlength="250"
        class="!mb-0"
        :placeholder="t('NOTE_PH')"
      />
    </label>
    <p
      v-if="current && Number(value) < Number(current.balance)"
      class="m-0 text-xs text-slate-500"
    >
      {{
        t('PARTIAL', {
          rest: money(
            Number(current.balance) - Number(value),
            current.currency
          ),
        })
      }}
    </p>
    <div class="flex justify-end gap-2 mt-1">
      <slot name="extra" />
      <woot-button
        type="button"
        variant="clear"
        color-scheme="secondary"
        size="small"
        @click="$emit('cancel')"
      >
        {{ t('CANCEL') }}
      </woot-button>
      <woot-button size="small" icon="checkmark" :is-loading="busy">
        {{ submitLabel || t('SUBMIT') }}
      </woot-button>
    </div>
  </form>
</template>
