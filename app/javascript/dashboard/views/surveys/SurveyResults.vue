<!--
  Plan-Encuestas — Clientes › Opinión de clientes (Surveys::Report): NPS, satisfacción, facilidad y cuántos contestan;
  cómo va en 6 meses; por persona del equipo y por encuesta; de qué hablan (temas con IA); la recuperación de las bajas
  y los últimos comentarios. Quien no ve todo, solo las respuestas que lo califican.
-->
<script>
import SurveysAPI from 'dashboard/api/surveys';

const PERIODS = [7, 30, 90, 365];

export default {
  name: 'SurveyResults',
  data() {
    return {
      days: 30,
      periods: PERIODS,
      surveyId: '',
      userId: '',
      surveys: [],
      report: null,
      loading: false,
    };
  },
  computed: {
    summary() {
      return (this.report && this.report.summary) || {};
    },
    accountId() {
      return this.$route.params.accountId;
    },
    maxTrend() {
      const rows = (this.report && this.report.trend) || [];
      return Math.max(1, ...rows.map(row => row.responses));
    },
  },
  mounted() {
    SurveysAPI.list().then(({ data }) => {
      this.surveys = data.surveys;
    });
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`SURVEYS.${key}`, params);
    },
    async load() {
      this.loading = true;
      const from = new Date(Date.now() - this.days * 86400000);
      try {
        const { data } = await SurveysAPI.results({
          from: from.toISOString().slice(0, 10),
          survey_id: this.surveyId || undefined,
          user_id: this.userId || undefined,
        });
        this.report = data;
      } finally {
        this.loading = false;
      }
    },
    show(value, suffix = '') {
      return value === null || value === undefined ? '—' : `${value}${suffix}`;
    },
    npsLabel(value) {
      return `${this.t('RESULTS.NPS')} ${this.show(value)}`;
    },
    bandClass(band) {
      if (['promoter', 'good'].includes(band)) return 'text-green-700';
      if (['detractor', 'bad'].includes(band)) return 'text-red-600';
      return 'text-amber-700';
    },
    contactLink(id) {
      return `/app/accounts/${this.accountId}/contacts/${id}`;
    },
  },
};
</script>

<template>
  <div class="flex flex-col w-full h-full gap-4 p-6 overflow-y-auto">
    <header class="flex flex-wrap items-end justify-between gap-3">
      <div>
        <h1 class="m-0 text-xl font-bold">{{ t('RESULTS.TITLE') }}</h1>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{
            report && !report.sees_all
              ? t('RESULTS.OWN')
              : t('RESULTS.SUBTITLE')
          }}
        </p>
      </div>
      <div class="flex flex-wrap gap-2">
        <select v-model.number="days" class="!mb-0 !w-auto" @change="load">
          <option v-for="d in periods" :key="d" :value="d">
            {{ t(`RESULTS.PERIODS.${d}`) }}
          </option>
        </select>
        <select v-model="surveyId" class="!mb-0 !w-auto" @change="load">
          <option value="">{{ t('RESULTS.ALL_SURVEYS') }}</option>
          <option v-for="s in surveys" :key="s.id" :value="s.id">
            {{ s.name }}
          </option>
        </select>
      </div>
    </header>

    <template v-if="report">
      <!-- Las cifras -->
      <div class="grid grid-cols-2 gap-3 md:grid-cols-6">
        <div
          v-for="card in [
            ['RESPONSES', show(summary.responses)],
            ['NPS', show(summary.nps)],
            ['CSAT', show(summary.csat, ' / 5')],
            ['CES', show(summary.ces, ' / 7')],
            ['RATE', show(summary.response_rate, '%')],
            ['LOW', show(summary.low)],
          ]"
          :key="card[0]"
          class="p-3 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
        >
          <p class="m-0 text-xs text-slate-500">
            {{ t(`RESULTS.${card[0]}`) }}
          </p>
          <p class="m-0 text-2xl font-semibold">{{ card[1] }}</p>
        </div>
      </div>
      <p v-if="summary.nps !== null" class="m-0 text-xs text-slate-500">
        {{ t('RESULTS.PROMOTERS') }} {{ summary.promoters }} ·
        {{ t('RESULTS.PASSIVES') }} {{ summary.passives }} ·
        {{ t('RESULTS.DETRACTORS') }} {{ summary.detractors }}
      </p>
      <p v-if="!summary.responses" class="m-0 text-sm text-slate-500">
        {{ t('RESULTS.EMPTY') }}
      </p>

      <div class="grid gap-4 lg:grid-cols-2">
        <!-- Cómo va -->
        <section
          class="p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
        >
          <h2 class="m-0 mb-2 text-sm font-semibold">
            {{ t('RESULTS.TREND') }}
          </h2>
          <div
            v-for="row in report.trend"
            :key="row.month"
            class="flex items-center gap-2 py-1 text-xs"
          >
            <span class="w-16 text-slate-500">{{ row.month }}</span>
            <span class="flex-1 h-3 rounded bg-slate-50 dark:bg-slate-700">
              <span
                class="block h-3 rounded bg-woot-400"
                :style="{ width: `${(row.responses * 100) / maxTrend}%` }"
              />
            </span>
            <span class="w-8 text-right">{{ row.responses }}</span>
            <span class="w-16 text-right">{{ npsLabel(row.nps) }}</span>
            <span class="w-14 text-right">{{ show(row.csat, '/5') }}</span>
          </div>
        </section>

        <!-- De qué hablan -->
        <section
          class="p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
        >
          <h2 class="m-0 mb-2 text-sm font-semibold">
            {{ t('RESULTS.THEMES') }}
          </h2>
          <p v-if="!report.themes.length" class="m-0 text-xs text-slate-500">
            {{ t('RESULTS.THEMES_EMPTY') }}
          </p>
          <span
            v-for="theme in report.themes"
            :key="theme.theme"
            class="inline-flex items-center gap-1 px-2 py-1 m-0.5 text-xs rounded-full bg-slate-50 dark:bg-slate-700"
          >
            {{ theme.theme }} · {{ theme.count }}
            <span v-if="theme.negative" class="text-red-600">
              ({{ t('RESULTS.NEGATIVE', { n: theme.negative }) }})
            </span>
          </span>
          <h3 class="m-0 mt-4 mb-1 text-sm font-semibold">
            {{ t('RESULTS.RECOVERY') }}
          </h3>
          <p class="m-0 text-xs text-slate-600 dark:text-slate-300">
            {{
              t('RESULTS.RECOVERY_TEXT', {
                low: report.recovery.low,
                with_case: report.recovery.with_case,
                closed: report.recovery.cases_closed,
                recovered: report.recovery.recovered,
              })
            }}
          </p>
        </section>

        <!-- Por persona -->
        <section
          v-if="report.by_person.length"
          class="p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
        >
          <h2 class="m-0 mb-2 text-sm font-semibold">
            {{ t('RESULTS.BY_PERSON') }}
          </h2>
          <table class="w-full text-xs">
            <thead>
              <tr class="text-left text-slate-500">
                <th>{{ t('RESULTS.PERSON') }}</th>
                <th>{{ t('RESULTS.COUNT') }}</th>
                <th>{{ t('RESULTS.CSAT') }}</th>
                <th>{{ t('RESULTS.NPS') }}</th>
                <th>{{ t('RESULTS.LOW') }}</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="person in report.by_person" :key="person.user_id">
                <td>{{ person.name }}</td>
                <td>{{ person.responses }}</td>
                <td>{{ show(person.csat) }}</td>
                <td>{{ show(person.nps) }}</td>
                <td>{{ person.low }}</td>
              </tr>
            </tbody>
          </table>
        </section>

        <!-- Por encuesta -->
        <section
          v-if="report.by_survey.length"
          class="p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
        >
          <h2 class="m-0 mb-2 text-sm font-semibold">
            {{ t('RESULTS.BY_SURVEY') }}
          </h2>
          <table class="w-full text-xs">
            <thead>
              <tr class="text-left text-slate-500">
                <th>{{ t('RESULTS.SURVEY') }}</th>
                <th>{{ t('RESULTS.COUNT') }}</th>
                <th>{{ t('RESULTS.CSAT') }}</th>
                <th>{{ t('RESULTS.NPS') }}</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="row in report.by_survey" :key="row.name">
                <td>{{ row.name }}</td>
                <td>{{ row.responses }}</td>
                <td>{{ show(row.csat) }}</td>
                <td>{{ show(row.nps) }}</td>
              </tr>
            </tbody>
          </table>
        </section>
      </div>

      <!-- Últimos comentarios -->
      <section
        v-if="report.comments.length"
        class="p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      >
        <h2 class="m-0 mb-2 text-sm font-semibold">
          {{ t('RESULTS.COMMENTS') }}
        </h2>
        <div
          v-for="row in report.comments"
          :key="row.id"
          class="py-2 text-sm border-b border-slate-50 dark:border-slate-700"
        >
          <p class="m-0 text-xs text-slate-500">
            <router-link
              v-if="row.contact_id"
              :to="contactLink(row.contact_id)"
            >
              {{ row.contact }}
            </router-link>
            · {{ row.survey }} ·
            <span :class="bandClass(row.band)">
              {{ row.band ? t(`BANDS.${row.band}`) : '' }}
            </span>
            · {{ new Date(row.at).toLocaleDateString() }}
          </p>
          <p class="m-0 whitespace-pre-line">{{ row.comment }}</p>
        </div>
      </section>
    </template>
    <p v-else-if="loading" class="text-sm text-slate-500">{{ t('LOADING') }}</p>
  </div>
</template>
