<!--
  Tablero de control — el detalle de un indicador, siempre igual (Bi::Board::Detail): tendencia de 12 periodos, contra
  el periodo anterior y el año pasado, desglose por cada corte, la lista del «quién» (cada renglón abre su registro),
  «¿cómo se calculó?» y la bitácora (revisiones y lo que se propuso o hizo, con aprobar/descartar). Aquí solo se ve:
  el Administrador ajusta la meta o lo quita en Dali · Constructor › Tableros («Ajustar en el Constructor»).
-->
<script>
import { useAlert } from 'dashboard/composables';
import ControlBoardsAPI from 'dashboard/api/controlBoards';
import TrendBars from './TrendBars.vue';
import { colorOf, formatValue, shortDate } from './format';

export default {
  name: 'IndicatorDetail',
  components: { TrendBars },
  props: {
    indicatorId: { type: Number, required: true },
    filters: { type: Object, default: () => ({}) },
    admin: { type: Boolean, default: false },
    builderPath: { type: String, default: '' },
  },
  emits: ['close', 'changed'],
  data() {
    return {
      detail: null,
      loading: true,
      dim: null,
    };
  },
  computed: {
    metric() {
      return (this.detail && this.detail.metric) || {};
    },
    result() {
      return (this.detail && this.detail.result) || {};
    },
    evaluation() {
      return (this.detail && this.detail.evaluation) || {};
    },
    indicator() {
      return (this.detail && this.detail.indicator) || {};
    },
    color() {
      return colorOf(this.evaluation.color || 'gray');
    },
    dims() {
      return Object.keys((this.detail && this.detail.breakdowns) || {});
    },
    breakdown() {
      return ((this.detail && this.detail.breakdowns) || {})[this.dim] || [];
    },
    breakdownMax() {
      return Math.max(...this.breakdown.map(r => Number(r.value) || 0), 1);
    },
    rows() {
      return this.result.rows || [];
    },
    how() {
      return this.result.how || {};
    },
    lastYear() {
      return this.detail ? this.detail.last_year : null;
    },
    log() {
      return (
        (this.detail && this.detail.log) || { checks: [], interventions: [] }
      );
    },
    whoLabel() {
      return 'block text-xs font-medium truncate text-woot-700 dark:text-woot-300';
    },
    learning() {
      const until = this.indicator.learning_until;
      return (
        this.indicator.state === 'learning' &&
        !!until &&
        until >= new Date().toISOString().slice(0, 10)
      );
    },
    grain() {
      const period = (this.result.period || {}).name || 'this_month';
      if (['today', 'last_7_days'].includes(period)) return 'day';
      if (['this_week', 'last_week', 'last_30_days'].includes(period))
        return 'week';
      return 'month';
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`CONTROL_BOARD.${key}`, params);
    },
    fmt(value, currency) {
      return formatValue(
        value,
        this.metric.unit,
        currency || this.result.currency
      );
    },
    rowValue(row) {
      if (row.value === null || row.value === undefined) return '';
      return formatValue(
        row.value,
        row.currency ? 'money' : this.metric.unit,
        row.currency
      );
    },
    date: shortDate,
    dot(color) {
      return colorOf(color).dot;
    },
    async load() {
      this.loading = true;
      try {
        const { data } = await ControlBoardsAPI.indicator(
          this.indicatorId,
          this.filters
        );
        this.detail = data;
        [this.dim] = Object.keys(data.breakdowns || {});
      } catch (error) {
        useAlert(
          (error.response &&
            error.response.data &&
            error.response.data.error) ||
            this.t('ERROR')
        );
        this.$emit('close');
      } finally {
        this.loading = false;
      }
    },
    open(path) {
      if (!path) return;
      this.$emit('close');
      this.$router.push(path);
    },
    editInBuilder() {
      const board = this.detail.indicator.dashboard_id;
      this.open(`${this.builderPath}&board=${board}`);
    },
    async decide(item, approve) {
      try {
        if (approve) await ControlBoardsAPI.approve(item.id);
        else await ControlBoardsAPI.reject(item.id);
        useAlert(approve ? this.t('APPROVED') : this.t('REJECTED'));
        this.$emit('changed');
        await this.load();
      } catch (error) {
        useAlert(
          (error.response &&
            error.response.data &&
            error.response.data.error) ||
            this.t('ERROR')
        );
      }
    },
  },
};
</script>

<template>
  <div
    class="fixed inset-0 z-50 flex justify-end backdrop"
    @click.self="$emit('close')"
  >
    <aside
      class="flex flex-col w-full h-full max-w-xl overflow-y-auto bg-white shadow-xl dark:bg-slate-900"
    >
      <header
        class="sticky top-0 z-10 flex items-start gap-2 px-4 py-3 bg-white border-b border-slate-100 dark:bg-slate-900 dark:border-slate-700"
      >
        <span class="w-3 h-3 mt-1.5 rounded-full shrink-0" :class="color.dot" />
        <div class="flex-1 min-w-0">
          <h2
            class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
          >
            {{ indicator.title || metric.name }}
          </h2>
          <p class="m-0 text-xs text-slate-500">{{ metric.about }}</p>
          <span
            v-if="learning"
            class="inline-block px-1.5 py-0.5 mt-1 text-[10px] rounded bg-sky-50 text-sky-700"
          >
            {{ t('LEARNING') }} · {{ t('LEARNING_TIP') }}
          </span>
        </div>
        <button
          type="button"
          class="p-1 rounded hover:bg-slate-100"
          @click="$emit('close')"
        >
          <fluent-icon icon="dismiss" size="16" />
        </button>
      </header>

      <p v-if="loading" class="p-4 m-0 text-sm text-slate-500">
        {{ t('LOADING') }}
      </p>
      <div v-else-if="detail" class="flex flex-col gap-5 p-4 text-sm">
        <section class="flex flex-wrap items-baseline gap-3">
          <span class="text-3xl font-bold">{{ fmt(result.value) }}</span>
          <span class="text-xs" :class="color.text">{{
            evaluation.reason
          }}</span>
        </section>

        <section>
          <h3 class="m-0 mb-2 text-xs font-semibold uppercase text-slate-500">
            {{ t('TREND') }}
          </h3>
          <TrendBars
            :series="result.series || []"
            :unit="metric.unit"
            :currency="result.currency"
            :goal="evaluation.goal || null"
            :grain="grain"
          />
        </section>

        <section class="grid grid-cols-2 gap-2">
          <div class="p-2 rounded bg-slate-25 dark:bg-slate-800">
            <p class="m-0 text-xs text-slate-500">{{ t('VS_PREVIOUS') }}</p>
            <p class="m-0 font-semibold">
              {{ fmt((result.compare || {}).value) }}
              <span
                v-if="
                  (result.compare || {}).change_pct !== null &&
                  (result.compare || {}).change_pct !== undefined
                "
                class="text-xs font-normal"
              >
                ({{ result.compare.change_pct }}%)
              </span>
            </p>
          </div>
          <div class="p-2 rounded bg-slate-25 dark:bg-slate-800">
            <p class="m-0 text-xs text-slate-500">{{ t('VS_LAST_YEAR') }}</p>
            <p class="m-0 font-semibold">
              {{ fmt((lastYear || {}).value) }}
              <span
                v-if="
                  lastYear &&
                  lastYear.change_pct !== null &&
                  lastYear.change_pct !== undefined
                "
                class="text-xs font-normal"
              >
                ({{ lastYear.change_pct }}%)
              </span>
            </p>
          </div>
        </section>

        <section v-if="dims.length">
          <div class="flex flex-wrap items-center gap-2 mb-2">
            <h3 class="m-0 text-xs font-semibold uppercase text-slate-500">
              {{ t('BREAKDOWN') }}
            </h3>
            <button
              v-for="key in dims"
              :key="key"
              type="button"
              class="px-2 py-0.5 text-xs rounded-full border"
              :class="
                dim === key
                  ? 'border-woot-500 text-woot-700 bg-woot-50'
                  : 'border-slate-200 text-slate-600'
              "
              @click="dim = key"
            >
              {{ t(`DIMS.${key}`) }}
            </button>
          </div>
          <p v-if="!breakdown.length" class="m-0 text-xs text-slate-500">
            {{ t('NO_ROWS') }}
          </p>
          <div
            v-for="(row, i) in breakdown"
            :key="i"
            class="flex items-center gap-2 py-0.5"
          >
            <button
              type="button"
              class="w-1/3 text-xs text-left truncate"
              :class="row.path ? 'text-woot-600 hover:underline' : ''"
              @click="open(row.path)"
            >
              {{ row.label }}
            </button>
            <div class="flex-1 h-2 rounded bg-slate-100 dark:bg-slate-700">
              <div
                class="h-full rounded bg-woot-500"
                :style="{
                  width: `${(Number(row.value) / breakdownMax) * 100}%`,
                }"
              />
            </div>
            <span class="w-24 text-xs text-right">{{ rowValue(row) }}</span>
          </div>
        </section>

        <section v-if="rows.length">
          <h3 class="m-0 mb-2 text-xs font-semibold uppercase text-slate-500">
            {{ t('WHO') }}
          </h3>
          <ul
            class="p-0 m-0 list-none divide-y divide-slate-50 dark:divide-slate-700"
          >
            <li
              v-for="(row, i) in rows"
              :key="i"
              class="flex items-center gap-2 py-1.5"
            >
              <button
                type="button"
                class="flex-1 min-w-0 text-left"
                @click="open(row.path)"
              >
                <span :class="whoLabel">
                  {{ row.label }}
                </span>
                <span class="block text-[11px] text-slate-500 truncate">
                  {{ row.detail }}
                </span>
              </button>
              <span class="text-xs whitespace-nowrap">{{ rowValue(row) }}</span>
            </li>
          </ul>
        </section>

        <section class="p-3 rounded bg-slate-25 dark:bg-slate-800">
          <h3 class="m-0 mb-1 text-xs font-semibold uppercase text-slate-500">
            {{ t('HOW') }}
          </h3>
          <p class="m-0 text-xs">
            <b>{{ t('FORMULA') }}:</b> {{ how.formula }}
          </p>
          <p class="m-0 text-xs">
            <b>{{ t('SOURCE') }}:</b> {{ how.source }}
          </p>
          <p v-if="metric.kind === 'flow'" class="m-0 text-xs">
            <b>{{ t('PERIOD') }}:</b> {{ date((how.period || {}).from) }} –
            {{ date((how.period || {}).to) }}
          </p>
          <p class="m-0 text-xs">
            <b>{{ t('SCOPE') }}:</b> {{ how.scope }}
          </p>
          <p v-if="how.currency" class="m-0 text-xs">
            <b>{{ t('CURRENCY') }}:</b> {{ how.currency }}
          </p>
          <p v-if="how.snapshot_note" class="m-0 text-xs text-slate-500">
            {{ how.snapshot_note }}
          </p>
          <p class="m-0 text-[11px] text-slate-500">
            {{ t('AS_OF', { at: date(result.as_of) }) }}
          </p>
        </section>

        <section v-if="log.interventions.length || log.checks.length">
          <h3 class="m-0 mb-2 text-xs font-semibold uppercase text-slate-500">
            {{ t('LOG') }}
          </h3>
          <div
            v-for="item in log.interventions"
            :key="`i${item.id}`"
            class="p-2 mb-2 border rounded border-slate-100 dark:border-slate-700"
          >
            <p class="m-0 text-xs font-medium">
              <span
                class="inline-block w-2 h-2 mr-1 rounded-full"
                :class="dot(item.color)"
              />
              {{
                t(`DOING.${item.status}`, {
                  title: item.title || item.indicator,
                })
              }}
              · {{ date(item.created_at) }}
            </p>
            <p
              v-if="item.diagnosis"
              class="m-0 mt-1 text-xs whitespace-pre-line text-slate-600 dark:text-slate-300"
            >
              {{ item.diagnosis }}
            </p>
            <div v-if="item.status === 'proposed'" class="flex gap-2 mt-2">
              <woot-button size="tiny" @click="decide(item, true)">
                {{ t('APPROVE') }}
              </woot-button>
              <woot-button
                size="tiny"
                variant="smooth"
                color-scheme="secondary"
                @click="decide(item, false)"
              >
                {{ t('REJECT') }}
              </woot-button>
            </div>
          </div>
          <p
            v-for="(check, i) in log.checks"
            :key="`c${i}`"
            class="flex items-center gap-1 m-0 text-[11px] text-slate-500"
          >
            <span
              class="inline-block w-2 h-2 rounded-full"
              :class="dot(check.color)"
            />
            {{ date(check.at) }} · {{ fmt((check.value || {}).value) }} ·
            {{ (check.value || {}).reason }}
          </p>
        </section>

        <section
          v-if="admin && detail.indicator && builderPath"
          class="pt-3 border-t border-slate-100 dark:border-slate-700"
        >
          <woot-button
            size="small"
            icon="edit"
            variant="smooth"
            @click="editInBuilder"
          >
            {{ t('EDIT_IN_BUILDER') }}
          </woot-button>
        </section>
      </div>
    </aside>
  </div>
</template>

<style scoped>
.backdrop {
  background: rgba(15, 23, 42, 0.35);
}
</style>
