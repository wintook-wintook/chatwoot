<!-- Anillo con el % de cumplimiento (verde / ámbar / rojo); sin nada que revisar, «—». -->
<script>
import { scoreTone, TONE_TEXT } from './scoreTone';

export default {
  name: 'ScoreRing',
  props: {
    score: { type: Number, default: null },
    size: { type: Number, default: 64 },
  },
  computed: {
    radius() {
      return 15.5;
    },
    circumference() {
      return 2 * Math.PI * this.radius;
    },
    dash() {
      const pct = this.score === null ? 0 : this.score;
      return `${(pct / 100) * this.circumference} ${this.circumference}`;
    },
    toneClass() {
      return TONE_TEXT[scoreTone(this.score)];
    },
  },
};
</script>

<template>
  <div
    class="relative flex items-center justify-center flex-shrink-0"
    :style="{ width: `${size}px`, height: `${size}px` }"
  >
    <svg viewBox="0 0 36 36" class="absolute inset-0 -rotate-90">
      <circle
        cx="18"
        cy="18"
        :r="radius"
        fill="none"
        stroke-width="3.5"
        class="stroke-slate-100 dark:stroke-slate-700"
      />
      <circle
        cx="18"
        cy="18"
        :r="radius"
        fill="none"
        stroke-width="3.5"
        stroke-linecap="round"
        stroke="currentColor"
        :stroke-dasharray="dash"
        :class="toneClass"
      />
    </svg>
    <span
      class="relative font-bold tabular-nums"
      :class="[toneClass, size >= 64 ? 'text-base' : 'text-xs']"
    >
      {{ score === null ? '—' : `${score}%` }}
    </span>
  </div>
</template>
