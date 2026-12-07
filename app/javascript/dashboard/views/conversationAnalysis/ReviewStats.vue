<!-- Los números de una persona en el período (Cases::Ai::ConversationStats): salen de la base, sin IA. -->
<script>
const T = 'CASE_TICKETS.BUSINESS_SUMMARY.ANALYSIS.REVIEW';
const KEYS = [
  'handled',
  'unanswered',
  'first_reply_minutes',
  'opportunities',
  'won',
];

export default {
  name: 'ReviewStats',
  props: {
    stats: { type: Object, default: () => ({}) },
    compact: { type: Boolean, default: false },
  },
  KEYS,
  methods: {
    value(key) {
      const v = this.stats && this.stats[key];
      if (v === null || v === undefined) return '—';
      return key === 'first_reply_minutes' ? this.duration(v) : v;
    },
    // 45 min · 3 h · 2 días
    duration(minutes) {
      if (minutes < 60) return this.$t(`${T}.MINUTES`, { count: minutes });
      if (minutes < 1440)
        return this.$t(`${T}.HOURS`, { count: Math.round(minutes / 60) });
      return this.$t(`${T}.DAYS`, { count: Math.round(minutes / 1440) });
    },
  },
};
</script>

<template>
  <dl
    class="grid gap-2 m-0"
    :class="compact ? 'grid-cols-5 text-xs' : 'grid-cols-2 sm:grid-cols-5'"
  >
    <div
      v-for="key in $options.KEYS"
      :key="key"
      class="flex flex-col p-2 rounded-md bg-slate-50 dark:bg-slate-700"
    >
      <dt class="text-[11px] text-slate-500 dark:text-slate-400">
        {{ $t(`CASE_TICKETS.BUSINESS_SUMMARY.ANALYSIS.REVIEW.STATS.${key}`) }}
      </dt>
      <dd
        class="m-0 font-semibold text-slate-800 dark:text-slate-100"
        :class="
          key === 'unanswered' && stats && stats.unanswered
            ? 'text-red-600 dark:text-red-400'
            : ''
        "
      >
        {{ value(key) }}
      </dd>
    </div>
  </dl>
</template>
