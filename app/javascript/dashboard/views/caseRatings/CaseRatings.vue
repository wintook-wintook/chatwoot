<!--
  Informes › Calificaciones (Plan-Organizador-Sectores F1.5, capacidad «Calificar al cerrar»): lo que calificaron los
  clientes en el mes al cerrar sus casos de servicio (1 a 5 en su liga /servicio). Promedio y cantidad por técnico,
  por tipo de caso y por cliente, cuántas se pidieron y los comentarios.
-->
<script>
import { format } from 'date-fns';
import { useAlert } from 'dashboard/composables';
import CaseRatingsAPI from 'dashboard/api/caseRatings';
import { frontendURL } from 'dashboard/helper/URLHelper';

const T = 'CASE_RATINGS';
const GROUPS = ['by_assignee', 'by_type', 'by_client'];

export default {
  name: 'CaseRatings',
  data() {
    return {
      month: format(new Date(), 'yyyy-MM'),
      report: null,
      loading: true,
      groups: GROUPS,
    };
  },
  computed: {
    summary() {
      return (this.report && this.report.summary) || {};
    },
    responseRate() {
      const { requested, count } = this.summary;
      if (!requested) return null;
      return Math.round((Math.min(count, requested) / requested) * 100);
    },
  },
  watch: {
    month: 'load',
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async load() {
      this.loading = true;
      try {
        const { data } = await CaseRatingsAPI.report(this.month);
        this.report = data;
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      } finally {
        this.loading = false;
      }
    },
    average(value) {
      return value === null || value === undefined ? '—' : value.toFixed(1);
    },
    starAverage(value) {
      return `★ ${this.average(value)}`;
    },
    countLabel(count) {
      return `· ${count}`;
    },
    stars(rating) {
      return '★'.repeat(rating) + '☆'.repeat(5 - rating);
    },
    name(row) {
      return row.name || this.t('NONE');
    },
    when(at) {
      return at ? format(new Date(at), 'dd/MM/yyyy') : '';
    },
    ticketUrl(id) {
      return frontendURL(
        `accounts/${this.$route.params.accountId}/tickets/${id}`
      );
    },
  },
};
</script>

<template>
  <div class="flex flex-col w-full h-full min-h-0 p-4 overflow-y-auto">
    <div class="flex items-start gap-2 mb-4">
      <woot-sidemenu-icon />
      <div class="flex-1">
        <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
          {{ t('TITLE') }}
        </h1>
        <p class="m-0 mt-1 text-sm text-slate-600 dark:text-slate-400">
          {{ t('SUBTITLE') }}
        </p>
      </div>
      <input
        v-model="month"
        type="month"
        class="!mb-0 !w-44"
        data-test="ratings-month"
      />
    </div>

    <p v-if="loading" class="m-0 text-sm text-slate-500">
      {{ t('LOADING') }}
    </p>
    <template v-else-if="report">
      <div class="grid gap-3 mb-5 sm:grid-cols-4">
        <div
          class="p-3 bg-white border rounded-lg dark:bg-slate-800 border-slate-200 dark:border-slate-700"
        >
          <p class="m-0 text-xs text-slate-500">{{ t('AVERAGE') }}</p>
          <p class="m-0 text-2xl font-semibold text-amber-500">
            {{ average(summary.average) }}
          </p>
        </div>
        <div
          class="p-3 bg-white border rounded-lg dark:bg-slate-800 border-slate-200 dark:border-slate-700"
        >
          <p class="m-0 text-xs text-slate-500">{{ t('COUNT') }}</p>
          <p class="m-0 text-2xl font-semibold">{{ summary.count }}</p>
        </div>
        <div
          class="p-3 bg-white border rounded-lg dark:bg-slate-800 border-slate-200 dark:border-slate-700"
        >
          <p class="m-0 text-xs text-slate-500">{{ t('REQUESTED') }}</p>
          <p class="m-0 text-2xl font-semibold">
            {{ summary.requested }}
            <span v-if="responseRate !== null" class="text-sm text-slate-500">
              {{ t('RATE', { n: responseRate }) }}
            </span>
          </p>
        </div>
        <div
          class="p-3 bg-white border rounded-lg dark:bg-slate-800 border-slate-200 dark:border-slate-700"
        >
          <p class="m-0 text-xs text-slate-500">{{ t('LOW') }}</p>
          <p class="m-0 text-2xl font-semibold text-red-600">
            {{ summary.low }}
          </p>
        </div>
      </div>

      <p v-if="!summary.count" class="m-0 mb-5 text-sm text-slate-500">
        {{ t('EMPTY') }}
      </p>
      <div v-else class="grid gap-4 mb-5 lg:grid-cols-3">
        <section
          v-for="group in groups"
          :key="group"
          class="p-3 bg-white border rounded-lg dark:bg-slate-800 border-slate-200 dark:border-slate-700"
          :data-test="`ratings-${group}`"
        >
          <h3 class="m-0 mb-2 text-sm font-semibold">
            {{ t(`GROUPS.${group}`) }}
          </h3>
          <div
            v-for="row in report[group]"
            :key="`${group}-${row.id}`"
            class="flex items-center justify-between py-1 text-sm border-t border-slate-100 dark:border-slate-700 first:border-t-0"
          >
            <span class="truncate">{{ name(row) }}</span>
            <span class="shrink-0 text-slate-600 dark:text-slate-300">
              <span class="text-amber-500">{{ starAverage(row.average) }}</span>
              {{ countLabel(row.count) }}
            </span>
          </div>
        </section>
      </div>

      <section
        v-if="report.comments.length"
        class="p-3 bg-white border rounded-lg dark:bg-slate-800 border-slate-200 dark:border-slate-700"
      >
        <h3 class="m-0 mb-2 text-sm font-semibold">{{ t('COMMENTS') }}</h3>
        <div
          v-for="row in report.comments"
          :key="row.ticket_id"
          class="py-2 text-sm border-t border-slate-100 dark:border-slate-700 first:border-t-0"
        >
          <div class="flex flex-wrap items-center gap-2">
            <span class="text-amber-500">{{ stars(row.rating) }}</span>
            <router-link :to="ticketUrl(row.ticket_id)" class="text-woot-600">
              {{ row.folio }}
            </router-link>
            <span class="text-slate-500">
              {{
                [row.client, row.assignee, row.case_type, when(row.at)]
                  .filter(Boolean)
                  .join(' · ')
              }}
            </span>
          </div>
          <p
            v-if="row.comment"
            class="m-0 mt-1 text-slate-700 dark:text-slate-200"
          >
            {{ row.comment }}
          </p>
        </div>
      </section>
    </template>
  </div>
</template>
