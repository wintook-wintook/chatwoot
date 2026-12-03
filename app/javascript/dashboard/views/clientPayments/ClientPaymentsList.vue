<!--
  Clientes › Obligaciones › Pagos del cliente (Plan-Organizador-Sectores F2 · C-PAGO-CLI, va siempre con Obligaciones):
  los pagos de todos los clientes por estado (por revisar, vencidos, pendientes, confirmados). Los comprobantes que
  subieron se confirman o se regresan aquí. Se registran en la ficha de cada organización. `embedded`: dentro de la
  pantalla de Obligaciones (sin su propio título).
-->
<script>
import { useAlert } from 'dashboard/composables';
import ClientPaymentsAPI from 'dashboard/api/clientPayments';
import PaymentItem from './PaymentItem.vue';

const T = 'CLIENT_PAYMENTS';
const TABS = ['reported', 'overdue', 'pending', 'confirmed'];

export default {
  name: 'ClientPaymentsList',
  components: { PaymentItem },
  props: {
    embedded: { type: Boolean, default: false },
  },
  data() {
    return { tab: 'reported', payments: [], counts: {}, loading: true };
  },
  computed: {
    tabs() {
      return TABS.map(key => ({
        key,
        label: this.t(`TABS.${key}`),
        count: this.counts[key] || 0,
      }));
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    setTab(key) {
      this.tab = key;
      this.load();
    },
    async load() {
      this.loading = true;
      try {
        const { data } = await ClientPaymentsAPI.list({ status: this.tab });
        this.payments = data.payments;
        this.counts = data.counts;
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      } finally {
        this.loading = false;
      }
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col w-full"
    :class="embedded ? '' : 'h-full p-6 overflow-y-auto'"
  >
    <header v-if="!embedded" class="max-w-4xl mb-4">
      <h1 class="m-0 text-xl font-semibold text-slate-900 dark:text-slate-25">
        {{ t('TITLE') }}
      </h1>
      <p class="m-0 mt-1 text-sm text-slate-500 dark:text-slate-400">
        {{ t('SUBTITLE') }}
      </p>
    </header>
    <nav
      class="flex flex-wrap max-w-4xl gap-1 mb-4 border-b border-slate-100 dark:border-slate-700"
    >
      <button
        v-for="item in tabs"
        :key="item.key"
        type="button"
        class="px-3 py-2 -mb-px text-sm bg-transparent rounded-none !border-x-0 !border-t-0 border-b-2"
        :class="
          tab === item.key
            ? 'border-woot-500 text-woot-600 font-medium'
            : 'border-transparent text-slate-500 hover:text-slate-700 dark:hover:text-slate-200'
        "
        :data-test="`payments-tab-${item.key}`"
        @click="setTab(item.key)"
      >
        {{ item.label }} ({{ item.count }})
      </button>
    </nav>
    <div class="flex flex-col max-w-4xl gap-2">
      <p v-if="loading" class="m-0 text-sm text-slate-500">
        {{ t('LOADING') }}
      </p>
      <p v-else-if="!payments.length" class="m-0 text-sm text-slate-500">
        {{ t('EMPTY_TAB') }}
      </p>
      <template v-else>
        <PaymentItem
          v-for="payment in payments"
          :key="payment.id"
          :payment="payment"
          show-client
          can-edit
          @changed="load"
        />
      </template>
    </div>
  </div>
</template>
