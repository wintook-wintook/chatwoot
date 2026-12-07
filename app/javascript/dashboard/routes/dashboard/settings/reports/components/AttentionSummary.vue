<script>
// Informes (2026-12-07): arriba de las gráficas — qué tanto se contesta a tiempo (solo personas), lo que contestó la IA
// aparte y cómo se mide (tiempos típicos, desde que escribe el cliente, sin chat interno). Lee el mismo resumen que las
// tarjetas (V2::Reports::Conversations::MetricBuilder#attention).
import { mapGetters } from 'vuex';
import { formatDuration } from 'dashboard/helper/durationText';

export default {
  name: 'AttentionSummary',
  props: {
    businessHours: { type: Boolean, default: false },
    showAi: { type: Boolean, default: true },
  },
  computed: {
    ...mapGetters({ summary: 'getAccountSummary' }),
    responses() {
      return Number(this.summary.responses_count || 0);
    },
    aiCount() {
      return Number(this.summary.ai_responses_count || 0);
    },
  },
  methods: {
    pct(value) {
      return value === null || value === undefined ? '--' : `${value}%`;
    },
    duration(value) {
      return formatDuration(value, this.$t.bind(this), this.$tc.bind(this));
    },
    tone(value) {
      if (value === null || value === undefined) return 'text-slate-700';
      if (value >= 80) return 'text-green-600 dark:text-green-400';
      if (value >= 50) return 'text-amber-600 dark:text-amber-400';
      return 'text-red-600 dark:text-red-400';
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-2 mb-3" data-test="attention-summary">
    <div class="grid grid-cols-1 gap-2 md:grid-cols-3">
      <div
        class="p-3 bg-white border rounded-md dark:bg-slate-800 border-slate-100 dark:border-slate-700"
      >
        <span class="text-sm text-slate-700 dark:text-slate-200">
          {{ $t('REPORT.ATTENTION.ON_TIME') }}
        </span>
        <div class="text-xl font-medium" :class="tone(summary.on_time_pct)">
          {{ pct(summary.on_time_pct) }}
        </div>
        <span class="text-xs text-slate-500">
          {{ $t('REPORT.ATTENTION.OF_RESPONSES', { n: responses }) }}
        </span>
      </div>
      <div
        class="p-3 bg-white border rounded-md dark:bg-slate-800 border-slate-100 dark:border-slate-700"
      >
        <span class="text-sm text-slate-700 dark:text-slate-200">
          {{ $t('REPORT.ATTENTION.WITHIN_HOUR') }}
        </span>
        <div class="text-xl font-medium" :class="tone(summary.within_hour_pct)">
          {{ pct(summary.within_hour_pct) }}
        </div>
        <span class="text-xs text-slate-500">
          {{ $t('REPORT.ATTENTION.OF_RESPONSES', { n: responses }) }}
        </span>
      </div>
      <div
        v-if="showAi"
        class="p-3 bg-white border rounded-md dark:bg-slate-800 border-slate-100 dark:border-slate-700"
      >
        <span class="text-sm text-slate-700 dark:text-slate-200">
          {{ $t('REPORT.ATTENTION.AI') }}
        </span>
        <div class="text-xl font-medium text-woot-600">
          {{ aiCount.toLocaleString() }}
        </div>
        <span class="text-xs text-slate-500">
          {{
            aiCount
              ? $t('REPORT.ATTENTION.AI_DETAIL', {
                  n: aiCount,
                  time: duration(summary.ai_reply_time),
                })
              : $t('REPORT.ATTENTION.AI_NONE')
          }}
        </span>
      </div>
    </div>
    <p class="text-xs text-slate-500 dark:text-slate-400">
      {{ $t('REPORT.ATTENTION.NOTE') }}
      <template v-if="businessHours">
        {{ $t('REPORT.ATTENTION.BUSINESS_HOURS_NOTE') }}
      </template>
    </p>
  </div>
</template>
