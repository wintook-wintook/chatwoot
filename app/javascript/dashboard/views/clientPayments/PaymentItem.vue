<!--
  Un pago del cliente (Plan-Organizador-Sectores F2 · C-PAGO-CLI): concepto, monto, fecha límite, estado, lo que le
  compartimos y su comprobante. Con permiso: confirmar o regresar el comprobante, cancelar o quitar.
-->
<script>
import { useAlert } from 'dashboard/composables';
import ClientPaymentsAPI from 'dashboard/api/clientPayments';

const T = 'CLIENT_PAYMENTS';
const STATE_CLASS = {
  pending: 'bg-slate-100 text-slate-700',
  overdue: 'bg-red-50 text-red-700',
  reported: 'bg-amber-50 text-amber-800',
  confirmed: 'bg-green-50 text-green-700',
  cancelled: 'bg-slate-50 text-slate-400',
};

export const money = (amount, currency) =>
  amount === null || amount === undefined
    ? ''
    : `$${Number(amount).toLocaleString('es-MX', {
        minimumFractionDigits: 2,
        maximumFractionDigits: 2,
      })} ${currency || 'MXN'}`;

export default {
  name: 'PaymentItem',
  props: {
    payment: { type: Object, required: true },
    showClient: { type: Boolean, default: false },
    canEdit: { type: Boolean, default: false },
  },
  emits: ['changed'],
  data() {
    return { busy: false };
  },
  computed: {
    stateClass() {
      return STATE_CLASS[this.payment.state] || STATE_CLASS.pending;
    },
    amountText() {
      return money(this.payment.amount, this.payment.currency);
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async run(action) {
      this.busy = true;
      try {
        await action();
        this.$emit('changed');
      } catch (e) {
        useAlert(this.t('SAVE_ERROR'));
      } finally {
        this.busy = false;
      }
    },
    confirm() {
      this.run(() => ClientPaymentsAPI.confirm(this.payment.id));
    },
    giveBack() {
      // eslint-disable-next-line no-alert
      const reason = window.prompt(this.t('RETURN_PROMPT'));
      if (reason === null) return;
      this.run(() => ClientPaymentsAPI.giveBack(this.payment.id, reason));
    },
    cancel() {
      this.run(() =>
        ClientPaymentsAPI.change(this.payment.id, { status: 'cancelled' })
      );
    },
    remove() {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t('REMOVE_CONFIRM'))) return;
      this.run(() => ClientPaymentsAPI.remove(this.payment.id));
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col gap-1 p-3 border rounded-lg border-slate-200 dark:border-slate-700"
    :data-test="`payment-${payment.id}`"
  >
    <div class="flex flex-wrap items-center gap-2">
      <span class="text-sm font-medium text-slate-800 dark:text-slate-100">
        {{ payment.concept }}
      </span>
      <span v-if="amountText" class="text-sm text-slate-600">
        {{ amountText }}
      </span>
      <span class="px-1.5 py-0.5 text-xs rounded" :class="stateClass">
        {{ t(`STATE.${payment.state}`) }}
      </span>
      <span class="text-xs text-slate-500">
        {{ t('DUE', { date: payment.due_on }) }}
      </span>
    </div>
    <p v-if="showClient" class="m-0 text-xs text-slate-600">
      {{ payment.client }}
      <span v-if="payment.user">
        · {{ t('OWNER', { name: payment.user }) }}
      </span>
    </p>
    <p
      v-if="payment.note"
      class="m-0 text-xs whitespace-pre-line text-slate-600 dark:text-slate-300"
    >
      {{ payment.note }}
    </p>
    <div class="flex flex-wrap items-center gap-3 text-xs">
      <a
        v-if="payment.attachment"
        :href="payment.attachment.url"
        target="_blank"
        rel="noopener noreferrer"
        class="underline text-woot-600"
      >
        {{ t('ATTACHMENT', { name: payment.attachment.name }) }}
      </a>
      <a
        v-if="payment.proof"
        :href="payment.proof.url"
        target="_blank"
        rel="noopener noreferrer"
        class="underline text-woot-600"
      >
        {{ t('PROOF', { name: payment.proof.name }) }}
      </a>
      <span v-if="payment.confirmed_by" class="text-slate-500">
        {{ t('CONFIRMED_BY', { name: payment.confirmed_by }) }}
      </span>
    </div>
    <div v-if="canEdit" class="flex flex-wrap gap-2 mt-1">
      <template v-if="payment.status === 'reported'">
        <woot-button size="tiny" :disabled="busy" @click="confirm">
          {{ t('CONFIRM') }}
        </woot-button>
        <woot-button
          size="tiny"
          variant="smooth"
          color-scheme="warning"
          :disabled="busy"
          @click="giveBack"
        >
          {{ t('RETURN') }}
        </woot-button>
      </template>
      <woot-button
        v-if="payment.status === 'pending'"
        size="tiny"
        variant="clear"
        color-scheme="secondary"
        :disabled="busy"
        @click="cancel"
      >
        {{ t('CANCEL') }}
      </woot-button>
      <woot-button
        size="tiny"
        variant="clear"
        color-scheme="alert"
        :disabled="busy"
        @click="remove"
      >
        {{ t('REMOVE') }}
      </woot-button>
    </div>
  </div>
</template>
