<!--
  Dashboard de ventas › Comprometidas (2026-12-17): lo que el cliente prometió pagar,
  por la fecha que dio. Arriba, cuatro cifras; luego, a elegir:
    · Columnas: Vencidas · Esta semana · Resto del mes · Después, cada una con su
      total por moneda y sus oportunidades (la más urgente primero);
    · Lista: lo mismo en tabla, con subtotal por corte.
  Abajo, «Comprometido por tipo». Filtros: los de la página (tipo, vendedor, equipo)
  más moneda y búsqueda. Recuerda la vista y la moneda.
  Datos: case_reports/pipeline_committed (PipelineCommittedBuilder).
-->
<script>
import CaseReportsAPI from 'dashboard/api/caseReports';
import { formatDay, moneyList } from 'dashboard/helper/caseCommercial';
import { loadCaseState, saveCaseState } from 'dashboard/helper/caseClasses';
import CommittedByType from './CommittedByType.vue';
import KpiTile from './KpiTile.vue';

const T = 'CASE_TICKETS.COMMERCIAL.METRICS.COMMITTED';
const CASE_CLASS = 'commercial';
const VIEWS = ['columns', 'list'];
const VIEW_ICONS = { columns: 'kanban', list: 'list' };
// De lo más urgente a lo más lejano; el color va con su título, nunca solo.
const TONES = {
  overdue: 'border-t-red-500',
  this_week: 'border-t-teal-500',
  rest_of_month: 'border-t-woot-500',
  later: 'border-t-slate-300',
};

export const addValues = lists => {
  const byCurrency = {};
  lists.flat().forEach(v => {
    const sum = byCurrency[v.currency] || { currency: v.currency, amount: 0 };
    sum.amount += v.amount || 0;
    byCurrency[v.currency] = sum;
  });
  return Object.values(byCurrency);
};

const clean = text =>
  String(text || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase();

export default {
  name: 'CommittedTab',
  components: { CommittedByType, KpiTile },
  props: {
    baseFilters: { type: Object, required: true },
  },
  emits: ['open'],
  data() {
    return {
      data: null,
      loading: false,
      view: 'columns',
      currency: '',
      search: '',
    };
  },
  computed: {
    accountId() {
      return this.$route.params.accountId;
    },
    views() {
      return VIEWS.map(key => ({
        key,
        icon: VIEW_ICONS[key],
        label: this.t(key === 'list' ? 'LIST' : 'COLUMNS'),
      }));
    },
    currencies() {
      return (this.data && this.data.currencies) || [];
    },
    totalCount() {
      return this.countOf(this.data && this.data.total);
    },
    // Con búsqueda, los totales son de lo que se ve.
    buckets() {
      const query = clean(this.search.trim());
      return ((this.data && this.data.buckets) || []).map(bucket => {
        const items = query
          ? bucket.items.filter(i =>
              clean(
                [i.folio, i.title, i.client, i.assignee_name].join(' ')
              ).includes(query)
            )
          : bucket.items;
        return {
          ...bucket,
          items,
          count: query ? items.length : bucket.count,
          values: query
            ? addValues([items.filter(i => i.amount)])
            : bucket.values,
          hidden: query ? 0 : bucket.count - items.length,
        };
      });
    },
    noMatch() {
      return !!this.search.trim() && !this.buckets.some(b => b.items.length);
    },
    // Las cuatro cifras de arriba (sin la búsqueda).
    tiles() {
      const by = key =>
        ((this.data && this.data.buckets) || []).find(b => b.key === key) || {
          count: 0,
          values: [],
        };
      const soon = [by('this_week'), by('rest_of_month')];
      const overdue = by('overdue');
      return [
        {
          key: 'TOTAL',
          value: moneyList(this.data.total),
          count: this.totalCount,
          open: {},
        },
        {
          key: 'OVERDUE',
          value: moneyList(overdue.values),
          count: overdue.count,
          warn: overdue.count > 0,
          open: { preset: 'overdue' },
        },
        {
          key: 'SOON',
          value: moneyList(addValues(soon.map(b => b.values))),
          count: soon.reduce((sum, b) => sum + b.count, 0),
          open: { preset: 'custom', from: soon[0].from, to: soon[1].to },
        },
        { key: 'SHARE', value: this.share },
      ];
    },
    // Qué parte de lo abierto ya está comprometida, por moneda.
    share() {
      const committed = (this.data && this.data.total) || [];
      const parts = ((this.data && this.data.open_value) || [])
        .filter(v => v.amount)
        .map(v => {
          const own = committed.find(c => c.currency === v.currency);
          const pct = Math.round(((own ? own.amount : 0) * 100) / v.amount);
          return { pct, currency: v.currency };
        });
      if (!parts.length) return '—';
      return parts.length === 1
        ? `${parts[0].pct}%`
        : parts.map(p => `${p.pct}% ${p.currency || ''}`).join(' · ');
    },
  },
  watch: {
    baseFilters: { deep: true, handler: 'fetch' },
  },
  created() {
    const saved = loadCaseState(this.accountId, CASE_CLASS).committedTab || {};
    if (VIEWS.includes(saved.view)) this.view = saved.view;
    this.currency = saved.currency || '';
    this.fetch();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    persist() {
      saveCaseState(this.accountId, CASE_CLASS, {
        committedTab: { view: this.view, currency: this.currency },
      });
    },
    setView(view) {
      this.view = view;
      this.persist();
    },
    onCurrency() {
      this.persist();
      this.fetch();
    },
    async fetch() {
      const { caseTypeId, assigneeId, teamId } = this.baseFilters;
      this.loading = true;
      try {
        const { data } = await CaseReportsAPI.getPipelineCommitted({
          caseTypeId,
          assigneeId,
          teamId,
          currency: this.currency || undefined,
        });
        this.data = data;
        // Una moneda guardada que ya no hay no deja la pestaña vacía.
        if (
          this.currency &&
          !data.total.length &&
          !data.currencies.includes(this.currency)
        ) {
          this.currency = '';
          this.onCurrency();
        }
      } catch (_e) {
        this.$emitter.emit('newToastMessage', {
          message: this.t('ERROR'),
          type: 'error',
        });
      } finally {
        this.loading = false;
      }
    },
    countOf(values) {
      return (values || []).reduce((sum, v) => sum + (v.count || 0), 0);
    },
    money(values) {
      return moneyList(values);
    },
    day(value) {
      return formatDay(value);
    },
    tone(key) {
      return TONES[key];
    },
    rangeText({ key, from, to }) {
      if (key === 'overdue') return this.t('RANGE.overdue');
      if (key === 'later')
        return this.t('RANGE.later', { from: this.day(from) });
      return from > to
        ? ''
        : this.t('RANGE.between', { from: this.day(from), to: this.day(to) });
    },
    lateText(item) {
      if (!item.days_late) return '';
      return item.days_late === 1
        ? this.t('LATE_ONE')
        : this.t('LATE', { days: item.days_late });
    },
    // La lista de oportunidades con las mismas comprometidas que suma la cifra.
    openList(filters = {}) {
      this.$emit('open', {
        result: 'open',
        committed: true,
        currency: this.currency,
        ...filters,
      });
    },
    openBucket(bucket) {
      this.openList(
        bucket.key === 'overdue'
          ? { preset: 'overdue' }
          : { preset: 'custom', from: bucket.from, to: bucket.to || '' }
      );
    },
    openCase(item) {
      this.$router.push({
        name: 'gestorTickets_detail',
        params: { id: String(item.id) },
        // El caso muestra «Volver a métricas» y regresa a esta misma pestaña.
        query: { back: this.$route.fullPath },
      });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-4" :class="loading ? 'opacity-60' : ''">
    <template v-if="data">
      <div class="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
        <KpiTile
          v-for="tile in tiles"
          :key="tile.key"
          :label="t(tile.key)"
          :sub="t(`${tile.key}_SUB`, { count: tile.count })"
          :value="tile.value"
          :warn="tile.warn"
          :clickable="!!tile.count"
          @open="openList(tile.open)"
        />
      </div>

      <div
        class="flex flex-wrap items-center gap-2 [&_select]:!h-8 [&_select]:!py-0"
      >
        <div
          class="inline-flex overflow-hidden border rounded-md border-slate-200 dark:border-slate-600"
          role="group"
        >
          <button
            v-for="v in views"
            :key="v.key"
            type="button"
            class="flex items-center gap-1.5 px-3 h-8 text-xs font-medium"
            :class="
              view === v.key
                ? 'bg-slate-800 text-white dark:bg-slate-100 dark:text-slate-900'
                : 'bg-white text-slate-600 dark:bg-slate-800 dark:text-slate-300'
            "
            :aria-pressed="view === v.key"
            :data-test="`view-${v.key}`"
            @click="setView(v.key)"
          >
            <fluent-icon :icon="v.icon" size="14" />
            {{ v.label }}
          </button>
        </div>
        <select
          v-if="currencies.length > 1 || currency"
          v-model="currency"
          class="!mb-0 text-sm w-44"
          :aria-label="t('ALL_CURRENCIES')"
          @change="onCurrency"
        >
          <option value="">{{ t('ALL_CURRENCIES') }}</option>
          <option v-for="c in currencies" :key="c" :value="c">{{ c }}</option>
        </select>
        <input
          v-model="search"
          type="search"
          class="!mb-0 !h-8 !px-3 text-sm !w-72 !border !border-solid !rounded-md !border-slate-200 dark:!border-slate-600"
          :placeholder="t('SEARCH')"
        />
      </div>

      <p
        v-if="!totalCount"
        class="m-0 py-10 text-sm text-center text-slate-500 dark:text-slate-400"
        data-test="empty"
      >
        {{ t('EMPTY') }}
      </p>
      <p
        v-else-if="noMatch"
        class="m-0 py-10 text-sm text-center text-slate-500 dark:text-slate-400"
      >
        {{ t('NO_MATCH') }}
      </p>

      <!-- Columnas -->
      <div
        v-else-if="view === 'columns'"
        class="grid items-start gap-3 md:grid-cols-2 xl:grid-cols-4"
      >
        <section
          v-for="bucket in buckets"
          :key="bucket.key"
          class="flex flex-col min-w-0 bg-white border border-t-4 rounded-lg border-slate-75 dark:bg-slate-800 dark:border-slate-700"
          :class="tone(bucket.key)"
          :data-test="`bucket-${bucket.key}`"
        >
          <button
            type="button"
            class="flex flex-col items-start w-full gap-0.5 p-3 text-left border-b border-slate-50 dark:border-slate-700 enabled:hover:bg-slate-25 dark:enabled:hover:bg-slate-700/40"
            :disabled="!bucket.count"
            :title="t('OPEN_LIST')"
            @click="openBucket(bucket)"
          >
            <span
              class="flex items-center w-full gap-2 text-sm font-semibold text-slate-800 dark:text-slate-100"
            >
              {{ t(`BUCKETS.${bucket.key}`) }}
              <span
                class="px-1.5 text-xs rounded-full tabular-nums bg-slate-100 dark:bg-slate-700"
              >
                {{ bucket.count }}
              </span>
            </span>
            <span class="text-xs text-slate-500 dark:text-slate-400">
              {{ rangeText(bucket) }}
            </span>
            <span
              class="text-lg font-bold tabular-nums"
              :class="
                bucket.key === 'overdue' && bucket.count
                  ? 'text-red-700 dark:text-red-400'
                  : 'text-slate-800 dark:text-slate-100'
              "
            >
              {{ money(bucket.values) }}
            </span>
          </button>
          <p
            v-if="!bucket.items.length"
            class="p-3 m-0 text-xs text-slate-400 dark:text-slate-500"
          >
            {{ t('EMPTY_COLUMN') }}
          </p>
          <div v-else class="flex flex-col max-h-[32rem] overflow-y-auto">
            <button
              v-for="item in bucket.items"
              :key="item.id"
              type="button"
              class="flex flex-col items-start flex-shrink-0 gap-0.5 p-3 text-left border-b border-slate-50 last:border-b-0 dark:border-slate-700 hover:bg-slate-25 dark:hover:bg-slate-700/40"
              @click="openCase(item)"
            >
              <span class="flex items-baseline w-full gap-2">
                <span
                  class="flex-1 text-sm font-semibold truncate text-slate-800 dark:text-slate-100"
                >
                  {{ item.client || item.title }}
                </span>
                <span
                  class="text-sm font-semibold tabular-nums text-slate-800 dark:text-slate-100"
                >
                  {{ money([item]) }}
                </span>
              </span>
              <span
                class="text-xs truncate text-slate-500 dark:text-slate-400 max-w-full"
              >
                {{ item.folio }} · {{ item.title }}
              </span>
              <span
                class="flex flex-wrap items-center gap-x-2 text-xs text-slate-600 dark:text-slate-300"
              >
                <span>{{ day(item.expected_close_at) }}</span>
                <span
                  v-if="item.days_late"
                  class="font-semibold text-red-700 dark:text-red-400"
                >
                  {{ lateText(item) }}
                </span>
                <span class="truncate">
                  {{ item.assignee_name || t('UNASSIGNED') }}
                </span>
              </span>
              <span
                v-if="item.moved"
                class="self-start px-1.5 text-[11px] rounded-full bg-amber-100 text-amber-800 dark:bg-amber-900/40 dark:text-amber-300"
                :title="t('MOVED_HINT')"
              >
                {{ t('MOVED', { n: item.moved }) }}
              </span>
              <span
                v-if="item.note"
                class="max-w-full text-xs italic truncate text-slate-500 dark:text-slate-400"
                :title="item.note"
              >
                {{ item.note }}
              </span>
            </button>
          </div>
          <button
            v-if="bucket.hidden"
            type="button"
            class="p-2 text-xs font-semibold text-woot-600 dark:text-woot-300 hover:underline"
            @click="openBucket(bucket)"
          >
            {{ t('MORE', { count: bucket.count }) }}
          </button>
        </section>
      </div>

      <!-- Lista con subtotales -->
      <section
        v-else
        class="p-4 overflow-x-auto bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
        data-test="committed-list"
      >
        <table class="w-full text-sm">
          <thead>
            <tr class="text-xs text-left uppercase text-slate-500">
              <th class="py-1 pr-3">{{ t('COLS.DATE') }}</th>
              <th class="py-1 pr-3">{{ t('COLS.CLIENT') }}</th>
              <th class="py-1 pr-3">{{ t('COLS.OPPORTUNITY') }}</th>
              <th class="py-1 pr-3">{{ t('COLS.SELLER') }}</th>
              <th class="py-1 pr-3">{{ t('COLS.STAGE') }}</th>
              <th class="py-1 pr-3">{{ t('COLS.NOTE') }}</th>
              <th class="py-1 text-right">{{ t('COLS.AMOUNT') }}</th>
            </tr>
          </thead>
          <tbody
            v-for="bucket in buckets"
            v-show="bucket.count"
            :key="bucket.key"
            class="text-slate-700 dark:text-slate-200"
          >
            <tr
              class="border-t bg-slate-25 dark:bg-slate-900/40 border-slate-100 dark:border-slate-600"
            >
              <td colspan="4" class="px-2 py-1.5 font-semibold">
                {{ t(`BUCKETS.${bucket.key}`) }}
                <span class="ml-1 text-xs font-normal text-slate-500">
                  {{ rangeText(bucket) }}
                </span>
              </td>
              <td colspan="3" class="py-1.5 font-semibold text-right">
                <button
                  type="button"
                  class="tabular-nums hover:underline"
                  :class="
                    bucket.key === 'overdue'
                      ? 'text-red-700 dark:text-red-400'
                      : 'text-woot-600 dark:text-woot-300'
                  "
                  :title="t('OPEN_LIST')"
                  @click="openBucket(bucket)"
                >
                  {{
                    t('SUBTOTAL', {
                      count: bucket.count,
                      amount: money(bucket.values),
                    })
                  }}
                </button>
              </td>
            </tr>
            <tr
              v-for="item in bucket.items"
              :key="item.id"
              class="border-t cursor-pointer border-slate-50 dark:border-slate-700 hover:bg-slate-25 dark:hover:bg-slate-700/40"
              @click="openCase(item)"
            >
              <td class="py-1.5 pr-3 whitespace-nowrap">
                {{ day(item.expected_close_at) }}
                <span
                  v-if="item.days_late"
                  class="block text-xs text-red-700 dark:text-red-400"
                >
                  {{ lateText(item) }}
                </span>
                <span
                  v-if="item.moved"
                  class="block text-xs text-amber-800 dark:text-amber-300"
                  :title="t('MOVED_HINT')"
                >
                  {{ t('MOVED', { n: item.moved }) }}
                </span>
              </td>
              <td class="py-1.5 pr-3 font-medium">{{ item.client || '—' }}</td>
              <td class="py-1.5 pr-3">
                <span class="font-mono text-xs font-semibold">
                  {{ item.folio }}
                </span>
                <span class="block max-w-xs truncate">{{ item.title }}</span>
              </td>
              <td class="py-1.5 pr-3">
                {{ item.assignee_name || t('UNASSIGNED') }}
              </td>
              <td class="py-1.5 pr-3">{{ item.stage || '—' }}</td>
              <td class="py-1.5 pr-3">
                <span class="block max-w-[14rem] truncate" :title="item.note">
                  {{ item.note || '—' }}
                </span>
              </td>
              <td class="py-1.5 text-right tabular-nums whitespace-nowrap">
                {{ money([item]) }}
              </td>
            </tr>
            <tr v-if="bucket.hidden">
              <td colspan="7" class="py-1.5">
                <button
                  type="button"
                  class="text-xs font-semibold text-woot-600 dark:text-woot-300 hover:underline"
                  @click="openBucket(bucket)"
                >
                  {{ t('MORE', { count: bucket.count }) }}
                </button>
              </td>
            </tr>
          </tbody>
        </table>
      </section>

      <CommittedByType :rows="data.by_type || []" @open="openList" />
    </template>
  </div>
</template>
