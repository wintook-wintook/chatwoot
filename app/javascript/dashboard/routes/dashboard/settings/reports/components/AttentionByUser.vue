<script>
// Informes › Conversaciones › Por usuario (2026-12-07): una tabla de cómo atiende cada persona — conversaciones,
// clientes esperando ahora, tiempos típicos, qué tanto contesta en menos de 5 minutos y oportunidades — y la IA en su
// propio renglón. Los mismos números que el análisis por usuario y Dali (Reports::AttentionByUser).
import { mapGetters } from 'vuex';
import AttentionReportAPI from 'dashboard/api/attentionReport';
import { formatDuration } from 'dashboard/helper/durationText';

const T = 'REPORT.ATTENTION.BY_USER';
const PERIODS = [7, 30, 90];

export default {
  name: 'AttentionByUser',
  data() {
    return {
      days: 30,
      businessHours: false,
      loading: false,
      failed: false,
      people: [],
      ai: null,
      team: null,
      periods: PERIODS,
    };
  },
  computed: {
    ...mapGetters({ canAnalyze: 'caseTickets/getCanViewBusinessSummary' }),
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
      this.failed = false;
      const until = Math.floor(Date.now() / 1000);
      try {
        const { data } = await AttentionReportAPI.fetch({
          since: until - this.days * 86400,
          until,
          businessHours: this.businessHours,
        });
        this.people = data.people || [];
        this.ai = data.ai || null;
        this.team = data.team || null;
      } catch {
        this.failed = true;
      } finally {
        this.loading = false;
      }
    },
    duration(value) {
      return formatDuration(value, this.$t.bind(this), this.$tc.bind(this));
    },
    pct(value) {
      return value === null || value === undefined ? '--' : `${value}%`;
    },
    tone(value) {
      if (value === null || value === undefined) return '';
      if (value >= 80) return 'text-green-600 dark:text-green-400';
      if (value >= 50) return 'text-amber-600 dark:text-amber-400';
      return 'text-red-600 dark:text-red-400';
    },
    analyzeRoute(row) {
      return {
        name: 'conversation_analysis',
        params: { accountId: this.$route.params.accountId },
        query: { user: row.user_id },
      };
    },
  },
};
</script>

<template>
  <section
    class="p-4 mb-4 bg-white border rounded-md dark:bg-slate-800 border-slate-100 dark:border-slate-700"
    data-test="attention-by-user"
  >
    <header class="flex flex-wrap items-center justify-between gap-2 mb-3">
      <div>
        <h3 class="text-base font-medium text-slate-800 dark:text-slate-100">
          {{ t('TITLE') }}
        </h3>
        <p class="text-xs text-slate-500 dark:text-slate-400">
          {{ t('SUBTITLE') }}
        </p>
      </div>
      <div class="flex items-center gap-3">
        <select
          v-model.number="days"
          class="!mb-0 !w-auto !py-1 text-sm"
          data-test="attention-days"
          @change="load"
        >
          <option v-for="d in periods" :key="d" :value="d">
            {{ t('LAST_DAYS', { n: d }) }}
          </option>
        </select>
        <label class="flex items-center gap-1 text-xs text-slate-600">
          <input v-model="businessHours" type="checkbox" @change="load" />
          {{ $t('REPORT.BUSINESS_HOURS') }}
        </label>
      </div>
    </header>

    <woot-loading-state v-if="loading" :message="t('LOADING')" />
    <p v-else-if="failed" class="text-sm text-red-600">{{ t('ERROR') }}</p>
    <p v-else-if="!people.length && !(ai && ai.responses)" class="text-sm">
      {{ t('EMPTY') }}
    </p>
    <div v-else class="overflow-x-auto">
      <table class="w-full text-sm text-left">
        <thead class="text-xs text-slate-500 dark:text-slate-400">
          <tr>
            <th class="py-2 pr-3">{{ t('PERSON') }}</th>
            <th class="py-2 pr-3 text-right">{{ t('HANDLED') }}</th>
            <th class="py-2 pr-3 text-right">{{ t('UNANSWERED') }}</th>
            <th class="py-2 pr-3 text-right">{{ t('FIRST_RESPONSE') }}</th>
            <th class="py-2 pr-3 text-right">{{ t('REPLY_TIME') }}</th>
            <th class="py-2 pr-3 text-right">{{ t('ON_TIME') }}</th>
            <th class="py-2 pr-3 text-right">{{ t('OPPORTUNITIES') }}</th>
            <th class="py-2 pr-3 text-right">{{ t('WON') }}</th>
            <th v-if="canAnalyze" class="py-2" />
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="row in people"
            :key="row.user_id"
            class="border-t border-slate-100 dark:border-slate-700"
            data-test="attention-row"
          >
            <td class="py-2 pr-3 font-medium">{{ row.name }}</td>
            <td class="py-2 pr-3 text-right">{{ row.handled }}</td>
            <td
              class="py-2 pr-3 text-right"
              :class="{ 'text-red-600 font-medium': row.unanswered > 0 }"
            >
              {{ row.unanswered }}
            </td>
            <td class="py-2 pr-3 text-right">
              {{ duration(row.first_response) }}
            </td>
            <td class="py-2 pr-3 text-right">{{ duration(row.reply_time) }}</td>
            <td class="py-2 pr-3 text-right" :class="tone(row.on_time_pct)">
              {{ pct(row.on_time_pct) }}
            </td>
            <td class="py-2 pr-3 text-right">{{ row.opportunities }}</td>
            <td class="py-2 pr-3 text-right">{{ row.won }}</td>
            <td v-if="canAnalyze" class="py-2 text-right whitespace-nowrap">
              <router-link
                :to="analyzeRoute(row)"
                class="text-xs text-woot-600 hover:underline"
              >
                {{ t('ANALYZE') }}
              </router-link>
            </td>
          </tr>
          <tr
            v-if="ai && ai.responses"
            class="border-t border-slate-100 dark:border-slate-700 text-woot-700 dark:text-woot-300"
            data-test="attention-ai-row"
          >
            <td class="py-2 pr-3 font-medium">{{ t('AI_ROW') }}</td>
            <td class="py-2 pr-3 text-right">--</td>
            <td class="py-2 pr-3 text-right">--</td>
            <td class="py-2 pr-3 text-right" colspan="2">
              {{
                t('AI_DETAIL', {
                  n: ai.responses,
                  time: duration(ai.reply_time),
                })
              }}
            </td>
            <td class="py-2 pr-3 text-right">{{ pct(ai.on_time_pct) }}</td>
            <td class="py-2 pr-3 text-right" :colspan="canAnalyze ? 3 : 2" />
          </tr>
        </tbody>
        <tfoot v-if="team && people.length > 1">
          <tr
            class="border-t-2 border-slate-200 dark:border-slate-600 font-medium"
          >
            <td class="py-2 pr-3">{{ t('TEAM') }}</td>
            <td class="py-2 pr-3 text-right">{{ team.handled }}</td>
            <td class="py-2 pr-3 text-right">{{ team.unanswered }}</td>
            <td class="py-2 pr-3 text-right">
              {{ duration(team.first_response) }}
            </td>
            <td class="py-2 pr-3 text-right">
              {{ duration(team.reply_time) }}
            </td>
            <td class="py-2 pr-3 text-right" :class="tone(team.on_time_pct)">
              {{ pct(team.on_time_pct) }}
            </td>
            <td class="py-2 pr-3" :colspan="canAnalyze ? 3 : 2" />
          </tr>
        </tfoot>
      </table>
      <p class="mt-2 text-xs text-slate-500 dark:text-slate-400">
        {{ t('NOTE') }}
      </p>
    </div>
  </section>
</template>
