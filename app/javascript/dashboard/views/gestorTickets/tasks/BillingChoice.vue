<!--
  Plan-Organizador-Sectores F1.3 — cómo se cobra un tiempo dedicado: entra en la póliza, cobrable o interno.
  Solo con la capacidad «Horas cobrables» y si a ese cliente se le cobra por hora (`available`, lo dice el servidor:
  tarifa o póliza con horas; 2026-12-03). v-model: 'included' | 'billable' | 'internal' | null (null = por omisión:
  póliza si el cliente tiene horas incluidas en un contrato; si no, cobrable; sin cliente, interno).
-->
<script>
import { mapGetters } from 'vuex';

export const BILLING_KINDS = ['included', 'billable', 'internal'];

export default {
  name: 'BillingChoice',
  model: { prop: 'value', event: 'input' },
  props: {
    value: { type: String, default: null },
    compact: { type: Boolean, default: false },
    // A este cliente se le cobra por hora (BillableHours.applies_to?): si no, no se pregunta.
    available: { type: Boolean, default: true },
  },
  emits: ['input'],
  computed: {
    ...mapGetters({ accountId: 'getCurrentAccountId' }),
    enabled() {
      return (
        this.available &&
        this.$store.getters['accounts/hasCapability'](
          this.accountId,
          'billable_hours'
        )
      );
    },
    kinds() {
      return BILLING_KINDS;
    },
  },
};
</script>

<template>
  <div v-if="enabled" class="space-y-1" data-test="billing-choice">
    <span
      v-if="!compact"
      class="text-sm font-medium text-slate-700 dark:text-slate-200"
    >
      {{ $t('TASK_REPORT.BILLING.LABEL') }}
    </span>
    <div class="flex flex-wrap items-center gap-2">
      <button
        v-for="kind in kinds"
        :key="kind"
        type="button"
        class="h-7 px-3 text-xs border rounded-full"
        :class="
          value === kind
            ? 'bg-woot-50 border-woot-300 text-woot-700 dark:bg-woot-900/40 dark:border-woot-600 dark:text-woot-200'
            : 'border-slate-200 text-slate-600 hover:bg-slate-50 dark:border-slate-600 dark:text-slate-300 dark:hover:bg-slate-700'
        "
        :data-test="`billing-${kind}`"
        @click="$emit('input', value === kind ? null : kind)"
      >
        {{ $t(`TASK_REPORT.BILLING.${kind.toUpperCase()}`) }}
      </button>
    </div>
    <p
      v-if="!compact && !value"
      class="m-0 text-xs text-slate-500 dark:text-slate-400"
    >
      {{ $t('TASK_REPORT.BILLING.AUTO') }}
    </p>
  </div>
</template>
