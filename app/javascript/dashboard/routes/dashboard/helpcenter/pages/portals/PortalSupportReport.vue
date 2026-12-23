<script setup>
// Soporte eficiente · F3 (docs/soporte_eficiente_plan.md): «Resultados». Cómo terminaron las revisiones de Dali en todas
// las empresas: resueltas, con una persona, sin confirmar y sin causa; por tema, y las que falta resolver con su plática.
import Spinner from 'shared/components/Spinner.vue';
import EmptyState from 'dashboard/components/widgets/EmptyState.vue';
import ReportMetricCard from 'dashboard/routes/dashboard/settings/reports/components/ReportMetricCard.vue';
import PortalCommentsAPI from 'dashboard/api/helpCenter/portalComments';
import { dynamicTime } from 'shared/helpers/timeHelper';
import { useAlert } from 'dashboard/composables';
import { useRoute, useRouter } from 'dashboard/composables/route';
import { useI18n } from 'dashboard/composables/useI18n';
import { computed, ref, watch } from 'vue';

const PERIODS = [7, 30, 90];
const METRICS = ['resolved', 'escalated', 'unconfirmed', 'open', 'no_cause'];
const COLUMNS = ['total', 'resolved', 'escalated', 'unconfirmed', 'no_cause'];
const BASE = 'HELP_CENTER.COMMUNITY_MODERATION.RESULTS';

const route = useRoute();
const router = useRouter();
const { t } = useI18n();

const days = ref(30);
const report = ref(null);
const loading = ref(false);

const total = computed(() => (report.value ? report.value.totals.total : 0));
const metrics = computed(() =>
  METRICS.map(key => {
    const count = report.value.totals[key] || 0;
    return {
      key,
      label: t(`${BASE}.METRIC.${key}`),
      hint: t(`${BASE}.HINT.${key}`),
      value: `${count} (${Math.round((count * 100) / total.value)}%)`,
    };
  })
);

async function load() {
  const asked = days.value;
  loading.value = true;
  try {
    const { data } = await PortalCommentsAPI.supportReport({
      portalSlug: route.params.portalSlug,
      days: asked,
    });
    // Si cambió el periodo mientras tanto, esa respuesta ya no va.
    if (asked === days.value) report.value = data;
  } catch (error) {
    useAlert(t('HELP_CENTER.COMMUNITY_MODERATION.LOAD_ERROR'));
  } finally {
    if (asked === days.value) loading.value = false;
  }
}

watch(() => route.params.portalSlug, load, { immediate: true });

function selectDays(value) {
  days.value = value;
  load();
}

function topicName(topic) {
  return t(`${BASE}.TOPIC.${topic || 'none'}`);
}

function openChat(row) {
  router.push({ query: { tab: 'chats', chat: row.chat_id } }).catch(() => {});
}
</script>

<template>
  <div class="flex flex-col" data-test="support-report">
    <div class="flex flex-wrap items-center gap-2 px-4 pt-3">
      <woot-button
        v-for="period in PERIODS"
        :key="period"
        size="small"
        :variant="days === period ? '' : 'smooth'"
        color-scheme="secondary"
        :data-test="`support-report-days-${period}`"
        @click="selectDays(period)"
      >
        {{ $t(`${BASE}.DAYS`, { count: period }) }}
      </woot-button>
    </div>
    <p class="px-4 pt-2 mb-0 text-sm text-slate-600 dark:text-slate-300">
      {{ $t(`${BASE}.INTRO`) }}
    </p>

    <div
      v-if="loading && !report"
      class="flex items-center justify-center px-4 py-6"
    >
      <Spinner />
    </div>
    <EmptyState v-else-if="!total" :title="$t(`${BASE}.EMPTY`)" />
    <div v-else :class="{ 'opacity-50': loading }">
      <div class="flex flex-wrap" data-test="support-report-metrics">
        <div
          v-for="metric in metrics"
          :key="metric.key"
          :data-test="`support-report-${metric.key}`"
        >
          <ReportMetricCard
            :label="metric.label"
            :value="metric.value"
            :info-text="metric.hint"
          />
        </div>
      </div>

      <h2 class="px-4 mt-2 mb-2 text-base font-medium">
        {{ $t(`${BASE}.BY_TOPIC`) }}
      </h2>
      <div class="px-4 overflow-x-auto">
        <table class="w-full text-sm text-slate-700 dark:text-slate-200">
          <thead>
            <tr class="border-b border-slate-75 dark:border-slate-700">
              <th class="py-2 pr-3 font-medium text-left">
                {{ $t(`${BASE}.TOPIC_LABEL`) }}
              </th>
              <th
                v-for="column in COLUMNS"
                :key="column"
                class="px-3 py-2 font-medium text-right"
              >
                {{ $t(`${BASE}.METRIC.${column}`) }}
              </th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="row in report.topics"
              :key="row.topic || 'none'"
              class="border-b border-slate-50 dark:border-slate-800"
              data-test="support-report-topic"
            >
              <td class="py-2 pr-3">{{ topicName(row.topic) }}</td>
              <td
                v-for="column in COLUMNS"
                :key="column"
                class="px-3 py-2 text-right tabular-nums"
              >
                {{ row[column] }}
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <template v-if="report.causes.length">
        <h2 class="px-4 mt-6 mb-2 text-base font-medium">
          {{ $t(`${BASE}.CAUSES`) }}
        </h2>
        <ul class="px-4 mb-0 text-sm list-none">
          <li
            v-for="cause in report.causes"
            :key="cause.code"
            class="flex items-baseline gap-3 py-1 text-slate-700 dark:text-slate-200"
          >
            <span class="w-8 font-medium text-right shrink-0 tabular-nums">
              {{ cause.count }}
            </span>
            <span class="break-words min-w-0">{{ cause.title }}</span>
          </li>
        </ul>
      </template>

      <h2 class="px-4 mt-6 mb-2 text-base font-medium">
        {{ $t(`${BASE}.PENDING`) }}
      </h2>
      <p
        v-if="!report.pending.length"
        class="px-4 text-sm text-slate-600 dark:text-slate-300"
      >
        {{ $t(`${BASE}.PENDING_EMPTY`) }}
      </p>
      <div
        v-for="row in report.pending"
        :key="row.id"
        class="px-4 py-3 border-b border-slate-50 dark:border-slate-800"
        data-test="support-report-pending"
      >
        <p class="mb-1 text-sm break-words text-slate-800 dark:text-slate-100">
          {{ row.problem }}
        </p>
        <div
          class="flex flex-wrap items-center gap-x-3 gap-y-1 text-xs text-slate-600 dark:text-slate-300"
        >
          <span>{{ row.account }}</span>
          <span>{{ topicName(row.topic) }}</span>
          <span>{{ $t(`${BASE}.STATUS.${row.status}`) }}</span>
          <span v-if="row.still_failing">
            {{ $t(`${BASE}.STILL`, { count: row.still_failing }) }}
          </span>
          <span>{{ dynamicTime(row.created_at) }}</span>
          <woot-button
            v-if="row.chat_id"
            size="tiny"
            variant="smooth"
            color-scheme="secondary"
            data-test="support-report-chat"
            @click="openChat(row)"
          >
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.FULL_CHAT') }}
          </woot-button>
        </div>
      </div>
    </div>
  </div>
</template>
