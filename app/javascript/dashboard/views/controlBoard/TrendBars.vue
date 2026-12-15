<!--
  Tablero de control — la tendencia de 12 periodos del detalle: una barra por periodo (la última es la actual, más
  clara porque va a medias) y la línea de la meta si la hay.
-->
<script>
import { formatValue, monthLabel, shortDate } from './format';

export default {
  name: 'TrendBars',
  props: {
    series: { type: Array, default: () => [] },
    unit: { type: String, default: 'count' },
    currency: { type: String, default: '' },
    goal: { type: Number, default: null },
    grain: { type: String, default: 'month' },
  },
  computed: {
    max() {
      const values = this.series.map(p => Number(p.value) || 0);
      return Math.max(...values, Number(this.goal) || 0, 1);
    },
    goalTop() {
      return this.goal ? `${100 - (this.goal / this.max) * 100}%` : null;
    },
  },
  methods: {
    height(point) {
      return `${Math.max(((Number(point.value) || 0) / this.max) * 100, 1)}%`;
    },
    label(point) {
      return this.grain === 'month'
        ? monthLabel(point.from)
        : shortDate(point.from);
    },
    title(point) {
      return `${shortDate(point.from)} – ${shortDate(point.to)}: ${formatValue(
        point.value,
        this.unit,
        this.currency
      )}`;
    },
  },
};
</script>

<template>
  <div>
    <div class="relative flex items-end h-32 gap-1">
      <div
        v-if="goalTop"
        class="absolute inset-x-0 border-t border-dashed border-woot-500"
        :style="{ top: goalTop }"
      />
      <div
        v-for="(point, i) in series"
        :key="point.from"
        class="flex-1 rounded-t"
        :class="i === series.length - 1 ? 'bg-woot-200' : 'bg-woot-500'"
        :style="{ height: height(point) }"
        :title="title(point)"
      />
    </div>
    <div class="flex gap-1 mt-1 text-[10px] text-slate-500">
      <span
        v-for="point in series"
        :key="`l${point.from}`"
        class="flex-1 text-center truncate"
      >
        {{ label(point) }}
      </span>
    </div>
  </div>
</template>
