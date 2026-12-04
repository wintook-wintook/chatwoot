<!--
  Plan-Organizador-Sectores F1.4 (C-COMPRAS) — pestaña «Pedidos al proveedor» de una oportunidad: lo que se pide para
  cumplir la venta (producto o descripción, cantidad, proveedor, costo y fecha estimada). «Llegó» le avisa al cliente
  por su conversación y deja la tarea de entregarlo o instalarlo al responsable. Margen contra la cotización ganada.
-->
<script>
import { useAlert } from 'dashboard/composables';
import PurchaseOrdersAPI from 'dashboard/api/purchaseOrders';
import { formatMoney } from 'dashboard/helper/caseCommercial';

const blank = () => ({
  description: '',
  quantity: 1,
  supplier: '',
  unit_cost: '',
  expected_on: '',
});

export default {
  name: 'PurchasesPanel',
  props: {
    ticket: { type: Object, required: true },
  },
  data() {
    return { panel: null, loading: true, saving: false, form: blank() };
  },
  computed: {
    parts() {
      return (this.panel && this.panel.parts) || [];
    },
    currency() {
      return this.ticket.currency || 'MXN';
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`PURCHASES.${key}`, params);
    },
    money(value) {
      return formatMoney(value, this.currency);
    },
    async load() {
      try {
        const { data } = await PurchaseOrdersAPI.panel(this.ticket.id);
        this.panel = data;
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
        this.panel = data;
        if (message) useAlert(message);
        this.$emit('updated');
        return true;
      } catch (e) {
        useAlert(
          (e.response && e.response.data && e.response.data.error) ||
            this.t('SAVE_ERROR')
        );
        return false;
      } finally {
        this.saving = false;
      }
    },
    async add() {
      if (!this.form.description.trim()) return;
      const ok = await this.run(() =>
        PurchaseOrdersAPI.add(this.ticket.id, this.form)
      );
      if (ok) this.form = blank();
    },
    arrived(part) {
      this.run(
        () =>
          PurchaseOrdersAPI.change(this.ticket.id, part.id, {
            status: 'arrived',
          }),
        this.t('ARRIVED_DONE')
      );
    },
    cancel(part) {
      this.run(() =>
        PurchaseOrdersAPI.change(this.ticket.id, part.id, {
          status: 'cancelled',
        })
      );
    },
    remove(part) {
      this.run(() => PurchaseOrdersAPI.remove(this.ticket.id, part.id));
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-4" data-test="purchases-panel">
    <p class="m-0 text-sm text-slate-500 dark:text-slate-400">
      {{ t('HINT') }}
    </p>
    <p v-if="loading" class="m-0 text-sm text-slate-500">{{ t('LOADING') }}</p>
    <template v-else-if="panel">
      <!-- Margen -->
      <div
        class="grid grid-cols-2 gap-3 p-3 border rounded-lg sm:grid-cols-4 border-slate-200 dark:border-slate-700"
      >
        <div>
          <p class="m-0 text-xs text-slate-500">{{ t('SOLD') }}</p>
          <p class="m-0 text-sm font-semibold">
            {{ panel.quote ? money(panel.sold) : t('NO_QUOTE') }}
          </p>
          <p v-if="panel.quote" class="m-0 text-xs text-slate-500">
            {{ panel.quote.folio }}
          </p>
        </div>
        <div>
          <p class="m-0 text-xs text-slate-500">{{ t('COST') }}</p>
          <p class="m-0 text-sm font-semibold">{{ money(panel.cost) }}</p>
        </div>
        <div>
          <p class="m-0 text-xs text-slate-500">{{ t('MARGIN') }}</p>
          <p
            class="m-0 text-sm font-semibold"
            :class="panel.margin < 0 ? 'text-red-600' : 'text-green-700'"
          >
            {{ panel.margin === null ? '—' : money(panel.margin) }}
          </p>
        </div>
        <div>
          <p class="m-0 text-xs text-slate-500">%</p>
          <p class="m-0 text-sm font-semibold">
            {{ panel.percent === null ? '—' : `${panel.percent} %` }}
          </p>
        </div>
      </div>

      <!-- Pedidos -->
      <p v-if="!parts.length" class="m-0 text-sm text-slate-500">
        {{ t('EMPTY') }}
      </p>
      <div
        v-for="part in parts"
        :key="part.id"
        class="flex flex-wrap items-start justify-between gap-2 p-3 border rounded-lg border-slate-200 dark:border-slate-700"
        :data-test="`purchase-${part.id}`"
      >
        <div class="flex flex-col gap-0.5">
          <span class="text-sm font-medium">
            {{
              t('LINE', {
                quantity: part.quantity,
                description: part.description,
              })
            }}
          </span>
          <span class="text-xs text-slate-500">
            {{ part.supplier || t('NO_SUPPLIER') }} ·
            {{ money(part.total_cost) }}
            <template v-if="part.expected_on">
              · {{ t('EXPECTED', { date: part.expected_on }) }}
            </template>
          </span>
          <span v-if="part.delivery_task" class="text-xs text-woot-600">
            {{ t('DELIVERY_TASK', { title: part.delivery_task.title }) }}
          </span>
        </div>
        <div class="flex items-center gap-2">
          <span
            class="px-2 py-0.5 text-xs rounded"
            :class="{
              'bg-amber-100 text-amber-800': part.status === 'ordered',
              'bg-green-100 text-green-800': part.status === 'arrived',
              'bg-slate-100 text-slate-600': part.status === 'cancelled',
            }"
          >
            {{ t(`STATUS.${part.status}`) }}
          </span>
          <template v-if="part.status === 'ordered'">
            <woot-button
              size="tiny"
              :disabled="saving"
              data-test="purchase-arrived"
              @click="arrived(part)"
            >
              {{ t('ARRIVED') }}
            </woot-button>
            <woot-button
              size="tiny"
              variant="clear"
              color-scheme="secondary"
              :disabled="saving"
              @click="cancel(part)"
            >
              {{ t('CANCEL') }}
            </woot-button>
          </template>
          <woot-button
            v-else
            size="tiny"
            variant="clear"
            color-scheme="alert"
            :disabled="saving"
            @click="remove(part)"
          >
            {{ t('REMOVE') }}
          </woot-button>
        </div>
      </div>

      <!-- Nuevo pedido -->
      <div
        class="grid grid-cols-1 gap-2 p-3 border border-dashed rounded-lg sm:grid-cols-6 border-slate-300 dark:border-slate-600"
      >
        <input
          v-model="form.description"
          class="!mb-0 sm:col-span-2"
          :placeholder="t('DESCRIPTION')"
          maxlength="200"
        />
        <input
          v-model="form.quantity"
          type="number"
          min="0.01"
          step="0.01"
          class="!mb-0"
          :placeholder="t('QUANTITY')"
        />
        <input
          v-model="form.supplier"
          class="!mb-0"
          :placeholder="t('SUPPLIER')"
          maxlength="120"
        />
        <input
          v-model="form.unit_cost"
          type="number"
          min="0"
          step="0.01"
          class="!mb-0"
          :placeholder="t('UNIT_COST')"
        />
        <input
          v-model="form.expected_on"
          type="date"
          class="!mb-0"
          :title="t('EXPECTED_ON')"
        />
        <div class="sm:col-span-6">
          <woot-button
            size="small"
            :is-loading="saving"
            data-test="purchase-add"
            @click="add"
          >
            {{ t('ADD') }}
          </woot-button>
        </div>
      </div>
    </template>
  </div>
</template>
