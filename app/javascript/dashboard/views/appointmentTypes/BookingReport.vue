<!--
  Plan-Agenda-Citas (Agenda avanzada) — reportes de las citas con tipo (Booking::Report): cuántas, faltas, canceladas,
  anticipos pendientes; por persona (citas, horas, ocupación contra su horario), por tipo y de dónde salieron.
-->
<script>
import AppointmentTypesAPI from 'dashboard/api/appointmentTypes';

export default {
  name: 'BookingReport',
  data() {
    return { days: 30, report: null };
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`APPOINTMENT_TYPES.REPORT.${key}`, params);
    },
    async load() {
      const { data } = await AppointmentTypesAPI.report(this.days);
      this.report = data;
    },
    async mark(row, change) {
      await AppointmentTypesAPI.mark(row.id, change);
      this.load();
    },
    when(row) {
      return new Date(row.starts_at).toLocaleString(undefined, {
        weekday: 'short',
        day: 'numeric',
        month: 'short',
        hour: '2-digit',
        minute: '2-digit',
      });
    },
    show(value, suffix = '') {
      return value === null || value === undefined ? '—' : `${value}${suffix}`;
    },
  },
};
</script>

<template>
  <div v-if="report" class="flex flex-col gap-4">
    <div class="grid grid-cols-2 gap-3 md:grid-cols-4">
      <div
        v-for="card in [
          ['TOTAL', report.total],
          ['NO_SHOW', report.no_show],
          ['CANCELLED', report.cancelled],
          ['DEPOSITS', report.deposits_pending],
        ]"
        :key="card[0]"
        class="p-3 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      >
        <p class="m-0 text-xs text-slate-500">{{ t(card[0]) }}</p>
        <p class="m-0 text-2xl font-semibold">{{ card[1] }}</p>
      </div>
    </div>
    <!-- Lo que falta marcar: anticipo por pagar o confirmación -->
    <section
      v-if="report.pending.length"
      class="p-4 bg-white border rounded-lg border-amber-100 dark:bg-slate-800 dark:border-slate-700"
    >
      <h2 class="m-0 mb-2 text-sm font-semibold">{{ t('PENDING') }}</h2>
      <div
        v-for="row in report.pending"
        :key="row.id"
        class="flex flex-wrap items-center justify-between gap-2 py-1 text-sm border-b border-slate-50"
      >
        <span>{{ when(row) }} · {{ row.title }}</span>
        <span class="flex gap-1">
          <woot-button
            v-if="row.deposit_status === 'pending'"
            size="tiny"
            variant="smooth"
            @click="mark(row, { deposit: 'paid' })"
          >
            {{ t('PAID', { amount: row.deposit_amount }) }}
          </woot-button>
          <woot-button
            v-if="row.confirmation_status === 'pending'"
            size="tiny"
            variant="smooth"
            @click="mark(row, { confirmation: 'confirmed' })"
          >
            {{ t('CONFIRMED') }}
          </woot-button>
        </span>
      </div>
    </section>
    <section
      class="p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
    >
      <h2 class="m-0 mb-2 text-sm font-semibold">{{ t('BY_PERSON') }}</h2>
      <table class="w-full text-xs">
        <thead>
          <tr class="text-left text-slate-500">
            <th>{{ t('PERSON') }}</th>
            <th>{{ t('MEETINGS') }}</th>
            <th>{{ t('HOURS') }}</th>
            <th>{{ t('OCCUPANCY') }}</th>
            <th>{{ t('NO_SHOW') }}</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="row in report.by_person" :key="row.user_id">
            <td>{{ row.name }}</td>
            <td>{{ row.meetings }}</td>
            <td>{{ row.hours }}</td>
            <td>{{ show(row.occupancy, '%') }}</td>
            <td>{{ row.no_show }}</td>
          </tr>
        </tbody>
      </table>
    </section>
    <section
      class="p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
    >
      <h2 class="m-0 mb-2 text-sm font-semibold">{{ t('BY_SOURCE') }}</h2>
      <p
        v-for="(count, source) in report.by_source"
        :key="source"
        class="m-0 text-sm"
      >
        {{ t(`SOURCES.${source || 'agenda'}`) }}: {{ count }}
      </p>
      <h2 class="m-0 mt-3 mb-2 text-sm font-semibold">{{ t('BY_TYPE') }}</h2>
      <p
        v-for="row in report.by_type"
        :key="row.appointment_type_id"
        class="m-0 text-sm"
      >
        {{ row.name }}: {{ row.meetings }}
      </p>
    </section>
  </div>
</template>
