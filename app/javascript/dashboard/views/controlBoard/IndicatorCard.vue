<!--
  Tablero de control — un indicador en el dashboard generado. La «gráfica» la escoge el servidor (chart):
  number = número + tendencia · table = la lista del «quién» · pair = dos líneas (indicador en pareja). Debajo, por qué
  tiene ese color y «qué se está haciendo» (lo último que propuso o hizo). Clic → el detalle. Tamaño (size, del
  Constructor): small = solo número, avance y color · medium = con tendencia o lista · large = igual, a todo lo ancho.
-->
<script>
import Sparkline from './Sparkline.vue';
import { colorOf, formatValue } from './format';

export default {
  name: 'IndicatorCard',
  components: { Sparkline },
  props: {
    card: { type: Object, required: true },
    size: { type: String, default: 'medium' },
  },
  emits: ['open', 'approve'],
  computed: {
    result() {
      return this.card.result || {};
    },
    metric() {
      return this.card.metric || {};
    },
    evaluation() {
      return this.card.evaluation || {};
    },
    color() {
      return colorOf(this.card.color);
    },
    value() {
      return formatValue(
        this.result.value,
        this.metric.unit,
        this.result.currency
      );
    },
    change() {
      const compare = this.result.compare || {};
      return compare.change_pct === null || compare.change_pct === undefined
        ? null
        : compare.change_pct;
    },
    changeGood() {
      if (this.change === null) return null;
      return this.metric.better === 'down'
        ? this.change <= 0
        : this.change >= 0;
    },
    target() {
      const target = this.evaluation.target || this.evaluation.goal;
      return target
        ? formatValue(target, this.metric.unit, this.result.currency)
        : null;
    },
    progress() {
      const pct = this.evaluation.pct;
      if (pct === null || pct === undefined) return null;
      return Math.min(Math.max(pct, 0), 100);
    },
    points() {
      return (this.result.series || []).map(p => p.value);
    },
    companionPoints() {
      const companion = this.card.companion;
      return companion ? (companion.series || []).map(p => p.value) : null;
    },
    rows() {
      return this.result.rows || [];
    },
    doing() {
      return this.card.doing;
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CONTROL_BOARD.${key}`, params);
    },
    rowValue(row) {
      return row.value === null || row.value === undefined
        ? ''
        : formatValue(
            row.value,
            row.currency ? 'money' : this.metric.unit,
            row.currency
          );
    },
  },
};
</script>

<template>
  <article
    class="flex flex-col gap-2 p-3 bg-white border rounded-lg cursor-pointer border-slate-100 dark:bg-slate-800 dark:border-slate-700 hover:border-woot-300"
    @click="$emit('open', card)"
  >
    <header class="flex items-start gap-2">
      <span
        class="w-2.5 h-2.5 mt-1.5 rounded-full shrink-0"
        :class="color.dot"
      />
      <h3
        class="flex-1 m-0 text-sm font-semibold text-slate-800 dark:text-slate-100"
      >
        {{ card.title }}
      </h3>
      <span
        v-if="card.state === 'learning'"
        class="px-1.5 py-0.5 text-[10px] rounded bg-sky-50 text-sky-700"
        :title="t('LEARNING_TIP')"
      >
        {{ t('LEARNING') }}
      </span>
      <span
        v-else-if="card.informative"
        class="px-1.5 py-0.5 text-[10px] rounded bg-slate-50 text-slate-500"
      >
        {{ t('INFORMATIVE') }}
      </span>
    </header>

    <p v-if="card.error" class="m-0 text-xs text-slate-500">{{ card.error }}</p>
    <template v-else>
      <div class="flex items-baseline gap-2">
        <span class="text-2xl font-bold text-slate-900 dark:text-slate-50">
          {{ value }}
        </span>
        <span
          v-if="change !== null"
          class="text-xs font-medium"
          :class="changeGood ? 'text-green-700' : 'text-red-700'"
          :title="t('VS_PREVIOUS')"
        >
          {{ change > 0 ? '▲' : change < 0 ? '▼' : '' }} {{ Math.abs(change) }}%
        </span>
      </div>

      <div v-if="target" class="flex flex-col gap-1">
        <div
          class="h-1.5 overflow-hidden rounded bg-slate-100 dark:bg-slate-700"
        >
          <div
            class="h-full"
            :class="color.dot"
            :style="{ width: `${progress || 0}%` }"
          />
        </div>
        <span class="text-xs text-slate-500">
          {{
            metric.better === 'down'
              ? t('CAP_IS', { value: target })
              : t('GOAL_IS', { value: target })
          }}
        </span>
      </div>

      <template v-if="size === 'small'" />
      <table
        v-else-if="card.chart === 'table' && rows.length"
        class="w-full text-xs"
      >
        <tbody>
          <tr
            v-for="(row, i) in rows"
            :key="i"
            class="border-t border-slate-50 dark:border-slate-700"
          >
            <td class="py-1 pr-2 truncate max-w-[12rem]">{{ row.label }}</td>
            <td class="py-1 text-right text-slate-500 whitespace-nowrap">
              {{ rowValue(row) || row.detail }}
            </td>
          </tr>
        </tbody>
      </table>
      <Sparkline
        v-else-if="points.length > 1"
        :points="points"
        :second="companionPoints"
      />

      <p v-if="size !== 'small'" class="m-0 text-xs" :class="color.text">
        {{ evaluation.reason }}
      </p>
      <div
        v-if="doing && size !== 'small'"
        class="flex items-center gap-1 px-2 py-1 text-xs rounded bg-slate-50 dark:bg-slate-900/40"
      >
        <fluent-icon icon="clipboard" size="12" />
        <span class="flex-1 truncate">
          {{
            t(`DOING.${doing.status}`, {
              title: doing.title || doing.indicator,
            })
          }}
        </span>
        <button
          v-if="doing.status === 'proposed'"
          type="button"
          class="font-medium text-woot-600 hover:underline"
          @click.stop="$emit('approve', doing)"
        >
          {{ t('APPROVE') }}
        </button>
      </div>
    </template>
  </article>
</template>
