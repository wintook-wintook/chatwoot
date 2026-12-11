<!-- Tablero de control — la tendencia chiquita de un indicador (SVG, sin librería). Los huecos (sin dato) se saltan. -->
<script>
export default {
  name: 'Sparkline',
  props: {
    points: { type: Array, default: () => [] },
    second: { type: Array, default: null },
    stroke: { type: String, default: '#2563eb' },
    height: { type: Number, default: 36 },
  },
  computed: {
    all() {
      return [...this.points, ...(this.second || [])].filter(
        v => v !== null && v !== undefined
      );
    },
    line() {
      return this.path(this.points);
    },
    secondLine() {
      return this.second ? this.path(this.second) : '';
    },
  },
  methods: {
    path(values) {
      if (this.all.length < 2) return '';
      const max = Math.max(...this.all);
      const min = Math.min(...this.all);
      const span = max - min || 1;
      const step = 100 / Math.max(values.length - 1, 1);
      return values
        .map((v, i) =>
          v === null || v === undefined
            ? null
            : `${(i * step).toFixed(1)},${(
                this.height -
                2 -
                ((v - min) / span) * (this.height - 4)
              ).toFixed(1)}`
        )
        .filter(Boolean)
        .join(' ');
    },
  },
};
</script>

<template>
  <svg
    v-if="line"
    :viewBox="`0 0 100 ${height}`"
    preserveAspectRatio="none"
    class="w-full"
    :style="{ height: `${height}px` }"
  >
    <polyline
      :points="line"
      fill="none"
      :stroke="stroke"
      stroke-width="2"
      vector-effect="non-scaling-stroke"
    />
    <polyline
      v-if="secondLine"
      :points="secondLine"
      fill="none"
      stroke="#f59e0b"
      stroke-width="2"
      stroke-dasharray="4 3"
      vector-effect="non-scaling-stroke"
    />
  </svg>
</template>
