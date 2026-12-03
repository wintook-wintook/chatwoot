<!--
  Ventas › Repartos (Venta en ruta y reparto):
    · «Armar reparto»: día, camión y chofer de la Flotilla y los pedidos por surtir (en el orden de entrega).
    · Cada reparto: «Mandar liga al chofer» (WhatsApp: él marca entregas y cobros sin usuario), las entregas (el
      capturista puede marcarlas de respaldo) y «Liquidar» con el efectivo que entregó: lo no entregado regresa a «por
      surtir» y queda la diferencia de efectivo.
-->
<script>
import { useAlert } from 'dashboard/composables';
import RouteSalesAPI from 'dashboard/api/routeSales';
import { money, todayISO } from './helpers';

const T = 'ROUTE_SALES.RUNS';

export default {
  name: 'DeliveryRuns',
  data() {
    return {
      runs: [],
      current: null,
      building: null,
      orders: [],
      fleet: { trucks: [], drivers: [] },
      cash: '',
      mark: null, // respaldo: { stop, status, collected, payment_method, received_by, note }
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
      const { data } = await RouteSalesAPI.runs();
      this.runs = data.runs;
    },
    async open(run) {
      const { data } = await RouteSalesAPI.run(run.id);
      this.current = data.run;
      this.cash = '';
    },
    async startBuild() {
      const [{ data: fleet }, { data: orders }] = await Promise.all([
        RouteSalesAPI.fleet(),
        RouteSalesAPI.orders({ status: 'to_fulfill' }),
      ]);
      this.fleet = fleet;
      this.orders = orders.orders;
      this.building = {
        run_on: todayISO(),
        asset_id: '',
        driver_id: '',
        quote_ids: [],
      };
    },
    pickTruck() {
      const truck = this.fleet.trucks.find(
        tr => tr.id === this.building.asset_id
      );
      if (truck && truck.default_driver_id)
        this.building.driver_id = truck.default_driver_id;
    },
    async saveBuild() {
      try {
        const { data } = await RouteSalesAPI.createRun(this.building);
        this.building = null;
        this.current = data.run;
        this.load();
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('ERROR'));
      }
    },
    async sendLink() {
      try {
        const { data } = await RouteSalesAPI.sendLink(this.current.id);
        useAlert(this.t(`SENT.${data.result}`, { url: data.url }));
        this.open(this.current);
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('ERROR'));
      }
    },
    startMark(stop) {
      this.mark = {
        stop,
        status: 'delivered',
        collected: stop.total,
        payment_method: 'cash',
        received_by: '',
        note: '',
      };
    },
    async saveMark() {
      const { stop, ...data } = this.mark;
      try {
        const res = await RouteSalesAPI.markStop(
          this.current.id,
          stop.id,
          data
        );
        this.current = res.data.run;
        this.mark = null;
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('ERROR'));
      }
    },
    async settle() {
      let force = false;
      if (this.current.summary.maybe_unsent) {
        // eslint-disable-next-line no-alert
        if (!window.confirm(this.t('MAYBE_UNSENT'))) return;
        force = true;
      }
      try {
        const { data } = await RouteSalesAPI.settle(
          this.current.id,
          this.cash,
          force
        );
        this.current = data.run;
        this.load();
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('ERROR'));
      }
    },
    // «Último reporte del chofer: hace 40 min» (su liga manda lo marcado cuando tiene señal).
    lastReport(run) {
      const at = run.summary.last_report_at;
      if (!at) return this.t('NO_REPORT');
      const minutes = Math.round((Date.now() - new Date(at).getTime()) / 60000);
      return this.t('LAST_REPORT', { minutes });
    },
    copyLink() {
      navigator.clipboard?.writeText(this.current.url);
      useAlert(this.t('COPIED'));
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
          <p class="m-0 mt-1 text-sm text-slate-500">{{ t('SUBTITLE') }}</p>
        </div>
        <woot-button
          v-if="!building"
          size="small"
          icon="add"
          @click="startBuild"
        >
          {{ t('BUILD') }}
        </woot-button>
      </header>

      <!-- Armar reparto -->
      <section
        v-if="building"
        class="flex flex-col gap-3 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-100"
      >
        <div class="grid gap-2 sm:grid-cols-3">
          <input v-model="building.run_on" type="date" class="!mb-0" />
          <select v-model="building.asset_id" class="!mb-0" @change="pickTruck">
            <option value="">{{ t('TRUCK') }}</option>
            <option v-for="tr in fleet.trucks" :key="tr.id" :value="tr.id">
              {{ tr.identifier ? `${tr.identifier} · ${tr.name}` : tr.name }}
            </option>
          </select>
          <select v-model="building.driver_id" class="!mb-0">
            <option value="">{{ t('DRIVER') }}</option>
            <option v-for="d in fleet.drivers" :key="d.id" :value="d.id">
              {{ d.name }}
            </option>
          </select>
        </div>
        <p class="m-0 text-sm font-medium">{{ t('PICK_ORDERS') }}</p>
        <p v-if="!orders.length" class="m-0 text-sm text-slate-500">
          {{ t('NO_ORDERS') }}
        </p>
        <label
          v-for="o in orders"
          :key="o.id"
          class="flex items-center gap-3 text-sm"
        >
          <input v-model="building.quote_ids" type="checkbox" :value="o.id" />
          <span class="font-mono">{{ o.folio }}</span>
          <span class="flex-1">{{ o.contact }}</span>
          <span class="tabular-nums">{{ money(o.total) }}</span>
        </label>
        <div class="flex justify-end gap-2">
          <woot-button
            size="small"
            variant="clear"
            color-scheme="secondary"
            @click="building = null"
          >
            {{ t('CANCEL') }}
          </woot-button>
          <woot-button
            size="small"
            :disabled="!building.quote_ids.length"
            @click="saveBuild"
          >
            {{ t('SAVE_BUILD', { n: building.quote_ids.length }) }}
          </woot-button>
        </div>
      </section>

      <!-- Un reparto -->
      <section
        v-if="current"
        class="flex flex-col gap-3 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-100"
        data-test="delivery-run"
      >
        <div class="flex flex-wrap items-center justify-between gap-2">
          <div>
            <p class="m-0 font-semibold">
              {{
                `${current.run_on} · ${current.truck || '—'} · ${
                  current.driver || '—'
                }`
              }}
            </p>
            <p class="m-0 text-xs text-slate-500">
              {{ t(`STATUS.${current.status}`) }}
            </p>
            <p v-if="current.driver_id" class="m-0 text-xs text-slate-500">
              {{ lastReport(current) }}
            </p>
          </div>
          <div v-if="current.status === 'open'" class="flex gap-2">
            <woot-button
              size="small"
              variant="smooth"
              icon="send"
              @click="sendLink"
            >
              {{ t('SEND_LINK') }}
            </woot-button>
            <woot-button
              size="small"
              variant="clear"
              icon="copy"
              @click="copyLink"
            >
              {{ t('COPY_LINK') }}
            </woot-button>
          </div>
        </div>
        <div
          v-for="s in current.stops"
          :key="s.id"
          class="flex flex-wrap items-center gap-3 px-3 py-2 text-sm rounded-lg bg-slate-50 dark:bg-slate-900"
        >
          <span class="w-6 text-slate-500">{{ s.position + 1 }}</span>
          <span class="font-mono">{{ s.folio }}</span>
          <span class="flex-1">{{ s.contact }}</span>
          <span class="tabular-nums">{{ money(s.total) }}</span>
          <span class="text-xs">{{ t(`STOP.${s.status}`) }}</span>
          <span v-if="s.payment_method" class="text-xs text-slate-500">
            {{ `${money(s.collected)} · ${t(`METHOD.${s.payment_method}`)}` }}
          </span>
          <woot-button
            v-if="current.status === 'open' && s.status === 'pending'"
            size="tiny"
            variant="smooth"
            @click="startMark(s)"
          >
            {{ t('MARK') }}
          </woot-button>
        </div>
        <form
          v-if="mark"
          class="grid gap-2 p-3 border rounded-lg sm:grid-cols-5 border-woot-100"
          @submit.prevent="saveMark"
        >
          <select v-model="mark.status" class="!mb-0">
            <option
              v-for="st in ['delivered', 'partial', 'returned']"
              :key="st"
              :value="st"
            >
              {{ t(`STOP.${st}`) }}
            </option>
          </select>
          <input
            v-model="mark.collected"
            type="number"
            min="0"
            step="0.01"
            class="!mb-0"
          />
          <select v-model="mark.payment_method" class="!mb-0">
            <option
              v-for="m in ['cash', 'transfer', 'credit']"
              :key="m"
              :value="m"
            >
              {{ t(`METHOD.${m}`) }}
            </option>
          </select>
          <input
            v-model="mark.received_by"
            type="text"
            class="!mb-0"
            :placeholder="t('RECEIVED_BY')"
          />
          <input
            v-model="mark.note"
            type="text"
            class="!mb-0"
            :placeholder="t('NOTE')"
          />
          <div class="flex justify-end gap-2 sm:col-span-5">
            <woot-button
              type="button"
              size="small"
              variant="clear"
              color-scheme="secondary"
              @click="mark = null"
            >
              {{ t('CANCEL') }}
            </woot-button>
            <woot-button type="submit" size="small">
              {{ t('SAVE') }}
            </woot-button>
          </div>
        </form>
        <!-- Liquidación -->
        <div
          class="grid gap-2 p-3 text-sm rounded-lg sm:grid-cols-4 bg-slate-50 dark:bg-slate-900"
        >
          <span>{{
            t('SUMMARY.DELIVERED', {
              n: current.summary.delivered,
              total: current.summary.orders,
            })
          }}</span>
          <span>{{
            t('SUMMARY.PARTIAL', {
              p: current.summary.partial,
              r: current.summary.returned,
            })
          }}</span>
          <span>{{
            t('SUMMARY.CASH', {
              cash: money(current.summary.cash),
              transfer: money(current.summary.transfer),
            })
          }}</span>
          <span>{{
            t('SUMMARY.CREDIT', { credit: money(current.summary.credit) })
          }}</span>
          <span v-if="current.summary.expenses">
            {{
              t('SUMMARY.EXPENSES', { amount: money(current.summary.expenses) })
            }}
          </span>
          <span
            v-if="current.summary.cash_counted !== null"
            class="font-semibold sm:col-span-4"
            :class="
              current.summary.difference < 0 ? 'text-red-600' : 'text-green-700'
            "
          >
            {{
              t('SUMMARY.DIFFERENCE', {
                counted: money(current.summary.cash_counted),
                diff: money(current.summary.difference),
              })
            }}
          </span>
        </div>
        <div
          v-if="current.status === 'open'"
          class="flex items-center justify-end gap-2"
        >
          <input
            v-model="cash"
            type="number"
            min="0"
            step="0.01"
            class="!mb-0 !w-48"
            :placeholder="t('CASH_COUNTED')"
          />
          <woot-button size="small" @click="settle">
            {{ t('SETTLE') }}
          </woot-button>
        </div>
      </section>

      <div
        v-for="run in runs"
        :key="run.id"
        class="flex flex-wrap items-center gap-3 px-4 py-2 text-sm bg-white rounded-lg cursor-pointer dark:bg-slate-800"
        @click="open(run)"
      >
        <span class="font-semibold">{{ run.run_on }}</span>
        <span class="flex-1">{{
          `${run.truck || '—'} · ${run.driver || '—'}`
        }}</span>
        <span class="text-xs text-slate-500">
          {{
            t('LIST_LINE', { d: run.summary.delivered, n: run.summary.orders })
          }}
        </span>
        <span class="text-xs">{{ t(`STATUS.${run.status}`) }}</span>
      </div>
      <p v-if="!runs.length && !building" class="m-0 text-sm text-slate-500">
        {{ t('EMPTY') }}
      </p>
    </div>
  </div>
</template>
