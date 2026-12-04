<!--
  Ventas › Ruta de hoy (Venta en ruta y reparto). El vendedor ve los clientes de su ruta del día en orden, con
  dirección y teléfono; en cada uno levanta el pedido (productos del catálogo y cantidades) o marca «No compró» con
  motivo. Quien ve todo Ventas elige de qué vendedor. Sirve en el celular; desde Dali: botón «Ruta de hoy».
-->
<script>
import { useAlert } from 'dashboard/composables';
import RouteSalesAPI from 'dashboard/api/routeSales';
import CatalogItemsAPI from 'dashboard/api/catalogItems';
import { money, todayISO, NO_SALE_REASONS } from './helpers';
import {
  newRef,
  isNetworkError,
  dayKey,
  saveDay,
  loadDay,
  saveCatalog,
  loadCatalog,
  searchCatalog,
  loadQueue,
  saveQueue,
  loadFailed,
  saveFailed,
  flush,
} from './offlineQueue';

const T = 'ROUTE_SALES.TODAY';

export default {
  name: 'RouteToday',
  data() {
    return {
      date: todayISO(),
      userId: '',
      rows: [],
      sellers: [],
      canPick: false,
      loading: false,
      ordering: null, // { contact_id, name, items: [{ catalog_item_id, name, price, quantity }] }
      query: '',
      results: [],
      reasons: NO_SALE_REASONS,
      // Sin señal: lo capturado se guarda en el celular y se manda después
      online: navigator.onLine,
      savedAt: null, // si se ve el día guardado en el celular (sin señal)
      queue: [],
      failed: [],
      sending: false,
      catalog: [],
      timer: null,
    };
  },
  computed: {
    accountId() {
      return this.$store.getters.getCurrentAccountId;
    },
    // Con Control de viáticos: «Registrar gasto» desde la ruta (gasolina, casetas, comida).
    hasExpenses() {
      return this.$store.getters['accounts/hasCapability'](
        this.accountId,
        'travel_expenses'
      );
    },
    key() {
      return dayKey(this.accountId, this.userId, this.date);
    },
    // El día con lo que aún no se manda encima (así se ve como ya hecho).
    shownRows() {
      return this.rows.map(row => {
        const op = this.queue.find(
          o =>
            o.payload.contact_id === row.contact_id &&
            o.payload.date === this.date &&
            (o.payload.user_id || '') === (this.userId || '')
        );
        if (!op) return row;
        if (op.type === 'no_sale')
          return {
            ...row,
            status: 'no_sale',
            no_sale_reason: op.payload.reason,
            unsent: true,
          };
        return {
          ...row,
          status: 'ordered',
          order: { folio: this.t('NOT_SENT_FOLIO'), total: op.total },
          unsent: true,
        };
      });
    },
    pending() {
      return this.shownRows.filter(r => r.status === 'pending').length;
    },
    orderTotal() {
      if (!this.ordering) return 0;
      return this.ordering.items.reduce(
        (sum, i) => sum + i.price * i.quantity,
        0
      );
    },
  },
  mounted() {
    this.queue = loadQueue(this.accountId);
    this.failed = loadFailed(this.accountId);
    this.catalog = loadCatalog(this.accountId).items;
    window.addEventListener('online', this.onOnline);
    window.addEventListener('offline', this.onOffline);
    this.timer = setInterval(() => {
      if (this.queue.length) this.send();
    }, 20000);
    this.load();
    this.loadCatalog();
    this.send();
  },
  beforeDestroy() {
    window.removeEventListener('online', this.onOnline);
    window.removeEventListener('offline', this.onOffline);
    clearInterval(this.timer);
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    money,
    onOnline() {
      this.online = true;
      this.send().then(() => this.load());
    },
    onOffline() {
      this.online = false;
    },
    async load() {
      this.loading = true;
      try {
        const { data } = await RouteSalesAPI.day({
          date: this.date,
          user_id: this.userId || undefined,
        });
        this.rows = data.rows;
        this.sellers = data.sellers;
        this.canPick = data.can_pick_seller;
        this.savedAt = null;
        saveDay(this.key, data);
      } catch (e) {
        if (!isNetworkError(e)) {
          useAlert(e.response?.data?.error || this.t('ERROR'));
          return;
        }
        // Sin señal: lo que se guardó en el celular la última vez
        const saved = loadDay(this.key);
        this.rows = saved?.rows || [];
        if (saved) {
          this.sellers = saved.sellers || this.sellers;
          this.canPick = saved.can_pick_seller;
        }
        this.savedAt = saved?.saved_at || null;
        this.online = false;
      } finally {
        this.loading = false;
      }
    },
    // El catálogo en el celular, para buscar productos sin señal.
    async loadCatalog() {
      try {
        const { data } = await RouteSalesAPI.catalog();
        this.catalog = data.catalog;
        saveCatalog(this.accountId, data.catalog);
      } catch (e) {
        // se queda el guardado
      }
    },
    startOrder(row) {
      this.ordering = { contact_id: row.contact_id, name: row.name, items: [] };
      this.results = [];
      this.query = '';
    },
    async search() {
      if (this.catalog.length) {
        this.results = searchCatalog(this.catalog, this.query);
        return;
      }
      try {
        const { data } = await CatalogItemsAPI.search({ q: this.query });
        this.results = (data.catalog_items || []).slice(0, 10);
      } catch (e) {
        useAlert(this.t('NO_CATALOG'));
      }
    },
    add(item) {
      const found = this.ordering.items.find(
        i => i.catalog_item_id === item.id
      );
      if (found) found.quantity += 1;
      else
        this.ordering.items.push({
          catalog_item_id: item.id,
          name: item.name,
          price: Number(item.price || 0),
          quantity: 1,
        });
    },
    enqueue(op) {
      this.queue = [
        ...loadQueue(this.accountId),
        { ...op, ref: newRef(), accountId: this.accountId, at: Date.now() },
      ];
      saveQueue(this.accountId, this.queue);
      this.send();
    },
    // Se guarda primero en el celular y luego se manda: con mala señal el vendedor no espera.
    saveOrder() {
      const name = this.ordering.name;
      this.enqueue({
        type: 'order',
        label: name,
        total: this.orderTotal,
        payload: {
          contact_id: this.ordering.contact_id,
          date: this.date,
          user_id: this.userId || undefined,
          items: this.ordering.items.map(i => ({
            catalog_item_id: i.catalog_item_id,
            quantity: i.quantity,
            unit_price: i.price, // se respeta el precio con el que se levantó
          })),
        },
      });
      this.ordering = null;
      useAlert(this.t('ORDER_QUEUED', { name }));
    },
    noSale(row, reason) {
      if (!reason) return;
      this.enqueue({
        type: 'no_sale',
        label: row.name,
        payload: {
          contact_id: row.contact_id,
          visit_id: row.visit_id,
          reason,
          date: this.date,
          user_id: this.userId || undefined,
        },
      });
    },
    sendOne(op) {
      if (op.type === 'no_sale')
        return RouteSalesAPI.noSale(
          op.payload.visit_id,
          op.payload.reason,
          op.payload.user_id
        );
      return RouteSalesAPI.order({ ...op.payload, client_ref: op.ref });
    },
    async send() {
      if (this.sending || !this.queue.length) return;
      this.sending = true;
      try {
        const before = this.failed.length;
        const { sent, queue, failed } = await flush(this.accountId, op =>
          this.sendOne(op)
        );
        this.queue = queue;
        this.failed = failed;
        if (failed.length > before) useAlert(this.t('SEND_FAILED'));
        if (sent) {
          this.online = true;
          this.load();
        }
      } finally {
        this.sending = false;
      }
    },
    dismissFailed() {
      this.failed = [];
      saveFailed(this.accountId, []);
    },
    savedTime(iso) {
      return new Date(iso).toLocaleTimeString([], {
        hour: '2-digit',
        minute: '2-digit',
      });
    },
    mapsUrl(address) {
      return `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(
        address
      )}`;
    },
  },
};
</script>

<template>
  <div class="flex flex-col w-full h-full p-4 overflow-y-auto sm:p-6">
    <div class="flex flex-col w-full max-w-3xl gap-3 mx-auto">
      <header class="flex flex-wrap items-end justify-between gap-2">
        <div>
          <h1
            class="m-0 text-xl font-semibold text-slate-900 dark:text-slate-25"
          >
            {{ t('TITLE') }}
          </h1>
          <p class="m-0 mt-1 text-sm text-slate-500">
            {{ t('PENDING', { n: pending, total: rows.length }) }}
          </p>
        </div>
        <div class="flex flex-wrap gap-2">
          <router-link
            v-if="hasExpenses"
            :to="{ name: 'travel_expenses' }"
            class="inline-flex items-center h-8 px-3 text-sm rounded-lg bg-woot-50 text-woot-700"
          >
            {{ t('ADD_EXPENSE') }}
          </router-link>
          <select
            v-if="canPick"
            v-model="userId"
            class="!mb-0 !w-44 !h-8 !py-0 text-sm"
            @change="load"
          >
            <option value="">{{ t('ME') }}</option>
            <option v-for="s in sellers" :key="s.id" :value="s.id">
              {{ s.name }}
            </option>
          </select>
          <input
            v-model="date"
            type="date"
            class="!mb-0 !h-8 !w-40"
            @change="load"
          />
        </div>
      </header>

      <!-- Señal y lo que falta por enviar (se guarda en el celular y se manda solo) -->
      <div class="flex flex-wrap items-center gap-2 text-xs">
        <span
          class="px-2 py-0.5 rounded-full"
          :class="
            online ? 'bg-green-50 text-green-700' : 'bg-red-50 text-red-700'
          "
        >
          {{ online ? t('ONLINE') : t('OFFLINE') }}
        </span>
        <span
          v-if="queue.length"
          class="px-2 py-0.5 rounded-full bg-amber-50 text-amber-700"
        >
          {{ sending ? t('SENDING') : t('TO_SEND', { n: queue.length }) }}
        </span>
        <woot-button
          v-if="queue.length"
          size="tiny"
          variant="smooth"
          :is-loading="sending"
          @click="send"
        >
          {{ t('SEND_NOW') }}
        </woot-button>
        <span v-if="savedAt" class="text-slate-500">
          {{ t('SAVED_AT', { time: savedTime(savedAt) }) }}
        </span>
      </div>
      <div
        v-if="failed.length"
        class="flex flex-col gap-1 p-3 text-sm rounded-lg bg-red-50 text-red-800"
      >
        <p class="m-0 font-semibold">{{ t('FAILED_TITLE') }}</p>
        <p v-for="f in failed" :key="f.ref" class="m-0">
          {{ `${f.label}: ${f.error}` }}
        </p>
        <woot-button
          size="tiny"
          variant="clear"
          color-scheme="alert"
          class="self-start"
          @click="dismissFailed"
        >
          {{ t('DISMISS') }}
        </woot-button>
      </div>

      <p v-if="!loading && !rows.length" class="m-0 text-sm text-slate-500">
        {{ t('EMPTY') }}
      </p>

      <section
        v-for="row in shownRows"
        :key="row.visit_id"
        class="flex flex-col gap-2 p-4 bg-white rounded-lg dark:bg-slate-800"
        :data-test="`route-row-${row.contact_id}`"
      >
        <div class="flex items-start justify-between gap-2">
          <div>
            <p class="m-0 font-semibold">{{ row.name }}</p>
            <a
              v-if="row.address"
              :href="mapsUrl(row.address)"
              target="_blank"
              rel="noopener noreferrer"
              class="text-sm text-woot-600"
            >
              {{ row.address }}
            </a>
            <p v-if="row.phone" class="m-0 text-sm">
              <a :href="`tel:${row.phone}`" class="text-woot-600">{{
                row.phone
              }}</a>
            </p>
          </div>
          <span
            class="px-2 py-0.5 text-xs rounded-full whitespace-nowrap"
            :class="{
              'bg-green-50 text-green-700': row.status === 'ordered',
              'bg-slate-100 text-slate-600': row.status === 'no_sale',
              'bg-amber-50 text-amber-700': row.status === 'pending',
            }"
          >
            {{ t(`STATUS.${row.status}`) }}
            <template v-if="row.unsent">{{ ` · ${t('UNSENT')}` }}</template>
          </span>
        </div>
        <p v-if="row.order" class="m-0 text-sm text-slate-600">
          {{
            t('ORDER_LINE', {
              folio: row.order.folio,
              total: money(row.order.total),
            })
          }}
        </p>
        <p v-if="row.no_sale_reason" class="m-0 text-sm text-slate-600">
          {{ t(`REASONS.${row.no_sale_reason}`) }}
        </p>
        <div v-if="row.status === 'pending'" class="flex flex-wrap gap-2">
          <woot-button size="small" icon="receipt" @click="startOrder(row)">
            {{ t('TAKE_ORDER') }}
          </woot-button>
          <select
            class="!mb-0 !w-44 !h-8 !py-0 text-sm"
            @change="noSale(row, $event.target.value)"
          >
            <option value="">{{ t('NO_SALE') }}</option>
            <option v-for="r in reasons" :key="r" :value="r">
              {{ t(`REASONS.${r}`) }}
            </option>
          </select>
        </div>

        <div
          v-if="ordering && ordering.contact_id === row.contact_id"
          class="flex flex-col gap-2 p-3 border rounded-lg border-woot-100"
        >
          <div class="flex gap-2">
            <input
              v-model="query"
              type="search"
              class="!mb-0 flex-1"
              :placeholder="t('SEARCH_PRODUCT')"
              @keyup.enter.prevent="search"
            />
            <woot-button size="small" variant="smooth" @click="search">
              {{ t('SEARCH') }}
            </woot-button>
          </div>
          <div v-if="results.length" class="flex flex-wrap gap-1">
            <button
              v-for="item in results"
              :key="item.id"
              type="button"
              class="px-2 py-1 text-xs border rounded border-woot-200 text-woot-700"
              @click="add(item)"
            >
              {{ `${item.name} · ${money(item.price)}` }}
            </button>
          </div>
          <div
            v-for="(item, i) in ordering.items"
            :key="item.catalog_item_id"
            class="flex items-center gap-2 text-sm"
          >
            <span class="flex-1">{{ item.name }}</span>
            <input
              v-model.number="item.quantity"
              type="number"
              min="0.01"
              step="1"
              class="!mb-0 !w-20 !h-8"
            />
            <span class="w-24 text-right tabular-nums">
              {{ money(item.price * item.quantity) }}
            </span>
            <woot-button
              size="tiny"
              variant="clear"
              color-scheme="alert"
              icon="dismiss"
              @click="ordering.items.splice(i, 1)"
            />
          </div>
          <div class="flex items-center justify-between">
            <span class="text-sm font-semibold">
              {{ t('TOTAL', { total: money(orderTotal) }) }}
            </span>
            <div class="flex gap-2">
              <woot-button
                size="small"
                variant="clear"
                color-scheme="secondary"
                @click="ordering = null"
              >
                {{ t('CANCEL') }}
              </woot-button>
              <woot-button
                size="small"
                :disabled="!ordering.items.length"
                @click="saveOrder"
              >
                {{ t('SAVE_ORDER') }}
              </woot-button>
            </div>
          </div>
        </div>
      </section>
    </div>
  </div>
</template>
