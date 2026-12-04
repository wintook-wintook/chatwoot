<!--
  Ventas › Pedidos (Venta en ruta y reparto): los pedidos levantados con su estado (por surtir, en reparto, entregado,
  parcial, cancelado). El vendedor ve los suyos; quien ve todo Ventas, todos. «Cancelar» solo si está por surtir.
-->
<script>
import RouteSalesAPI from 'dashboard/api/routeSales';
import { money } from './helpers';

const T = 'ROUTE_SALES.ORDERS';
export const ORDER_STATUSES = [
  'to_fulfill',
  'in_delivery',
  'delivered',
  'partial',
  'cancelled',
];

export default {
  name: 'RouteOrders',
  data() {
    return {
      status: 'to_fulfill',
      orders: [],
      total: 0,
      statuses: ORDER_STATUSES,
    };
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    money,
    async load() {
      const { data } = await RouteSalesAPI.orders({
        status: this.status || undefined,
      });
      this.orders = data.orders;
      this.total = data.total;
    },
    async cancel(order) {
      await RouteSalesAPI.cancelOrder(order.id);
      this.load();
    },
  },
};
</script>

<template>
  <div class="flex flex-col w-full h-full p-6 overflow-y-auto">
    <div class="flex flex-col w-full max-w-5xl gap-4 mx-auto">
      <header class="flex flex-wrap items-end justify-between gap-3">
        <div>
          <h1
            class="m-0 text-xl font-semibold text-slate-900 dark:text-slate-25"
          >
            {{ t('TITLE') }}
          </h1>
          <p class="m-0 mt-1 text-sm text-slate-500">
            {{ t('TOTAL', { total: money(total), n: orders.length }) }}
          </p>
        </div>
        <select v-model="status" class="!mb-0 !w-48" @change="load">
          <option value="">{{ t('ALL') }}</option>
          <option v-for="s in statuses" :key="s" :value="s">
            {{ t(`STATUS.${s}`) }}
          </option>
        </select>
      </header>
      <p v-if="!orders.length" class="m-0 text-sm text-slate-500">
        {{ t('EMPTY') }}
      </p>
      <table
        v-else
        class="w-full text-sm bg-white rounded-lg dark:bg-slate-800"
      >
        <thead>
          <tr class="text-xs text-left text-slate-500">
            <th class="px-3 py-2">{{ t('COLS.FOLIO') }}</th>
            <th class="px-3 py-2">{{ t('COLS.CLIENT') }}</th>
            <th class="px-3 py-2">{{ t('COLS.SELLER') }}</th>
            <th class="px-3 py-2 text-right">{{ t('COLS.TOTAL') }}</th>
            <th class="px-3 py-2">{{ t('COLS.STATUS') }}</th>
            <th class="px-3 py-2" />
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="o in orders"
            :key="o.id"
            class="border-t border-slate-100 dark:border-slate-700"
          >
            <td class="px-3 py-2 font-mono">
              <router-link
                :to="{ name: 'gestorTickets_quote', params: { id: o.id } }"
                class="text-woot-600"
              >
                {{ o.folio }}
              </router-link>
            </td>
            <td class="px-3 py-2">{{ o.contact }}</td>
            <td class="px-3 py-2">{{ o.seller || '—' }}</td>
            <td class="px-3 py-2 text-right tabular-nums">
              {{ money(o.total) }}
            </td>
            <td class="px-3 py-2">{{ t(`STATUS.${o.order_status}`) }}</td>
            <td class="px-3 py-2 text-right">
              <woot-button
                v-if="o.order_status === 'to_fulfill'"
                size="tiny"
                variant="clear"
                color-scheme="alert"
                @click="cancel(o)"
              >
                {{ t('CANCEL') }}
              </woot-button>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>
