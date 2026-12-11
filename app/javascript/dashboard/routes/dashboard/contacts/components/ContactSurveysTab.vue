<!--
  Plan-Encuestas (2026-12-08) — pestaña «Encuestas» del contacto (junto a Notas): todas las que contestó, cada una con
  sus respuestas pregunta por pregunta, las que se le mandaron y no contesta, «Mandar encuesta» / «Llenar con el
  cliente» y «Analizar con Dali»: el diagnóstico de todo lo que ha contestado (Surveys::ContactDiagnosis), que se guarda
  en el contacto y avisa si hay respuestas nuevas desde el último. Solo con el módulo Encuestas.
-->
<script>
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import SurveysAPI from 'dashboard/api/surveys';
import SurveyFillModal from 'dashboard/components/surveys/SurveyFillModal.vue';
import SurveySendModal from 'dashboard/components/surveys/SurveySendModal.vue';

const SCALE = { nps: 10, rating: 5, ces: 7 };
const STATUS_CLASS = {
  happy: 'bg-green-50 text-green-800 dark:bg-green-900/30 dark:text-green-200',
  neutral: 'bg-slate-50 text-slate-700 dark:bg-slate-800 dark:text-slate-200',
  at_risk:
    'bg-amber-50 text-amber-800 dark:bg-amber-900/30 dark:text-amber-200',
  upset: 'bg-red-50 text-red-700 dark:bg-red-900/30 dark:text-red-200',
};

export default {
  name: 'ContactSurveysTab',
  components: { SurveyFillModal, SurveySendModal },
  props: {
    contactId: { type: Number, required: true },
  },
  data() {
    return {
      loading: true,
      responses: [],
      pending: [],
      questions: {},
      surveys: [],
      diagnosis: null,
      analyzing: false,
      open: {},
      filling: false,
      sending: false,
    };
  },
  computed: {
    average() {
      const values = this.responses.map(r => r.csat).filter(v => v);
      if (!values.length) return null;
      return (values.reduce((a, b) => a + b, 0) / values.length).toFixed(1);
    },
    statusClass() {
      return STATUS_CLASS[this.diagnosis?.status] || STATUS_CLASS.neutral;
    },
  },
  watch: {
    contactId() {
      this.load();
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`SURVEYS.CONTACT_TAB.${key}`, params);
    },
    async load() {
      this.loading = true;
      try {
        const { data } = await SurveysAPI.responses({
          contact_id: this.contactId,
        });
        this.responses = data.responses;
        this.pending = data.pending;
        this.questions = data.questions || {};
        this.diagnosis = data.diagnosis;
        if (!this.surveys.length) {
          const list = await SurveysAPI.list();
          this.surveys = list.data.surveys.filter(s => s.active);
        }
      } finally {
        this.loading = false;
      }
    },
    async analyze() {
      this.analyzing = true;
      try {
        const { data } = await SurveysAPI.diagnose(this.contactId);
        this.diagnosis = data.diagnosis;
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('ERROR'));
      } finally {
        this.analyzing = false;
      }
    },
    toggle(id) {
      this.open = { ...this.open, [id]: !this.open[id] };
    },
    // Las respuestas en el orden de la encuesta, con su valor en palabras.
    rows(response) {
      const asked = this.questions[response.survey_id] || {};
      const answers = response.answers || {};
      const order = [
        ...Object.keys(asked).filter(key => key in answers),
        ...Object.keys(answers).filter(key => !(key in asked)),
      ];
      return order.map(key => ({
        key,
        text: answers[key].text || asked[key]?.text || key,
        value: this.valueText(answers[key]),
      }));
    },
    valueText(answer) {
      const { type, value } = answer;
      if (value === null || value === undefined || value === '') return '—';
      if (SCALE[type]) return `${value} / ${SCALE[type]}`;
      if (type === 'yesno') {
        return ['yes', 'si', 'sí', true, 'true'].includes(value)
          ? this.t('YES')
          : this.t('NO');
      }
      if (Array.isArray(value)) return value.join(', ');
      return String(value);
    },
    score(response) {
      if (response.nps !== null && response.nps !== undefined) {
        return `NPS ${response.nps}`;
      }
      if (response.csat) return `${response.csat} / 5`;
      return '';
    },
    bandClass(band) {
      if (['promoter', 'good'].includes(band)) return 'text-green-700';
      if (['detractor', 'bad'].includes(band)) return 'text-red-600';
      return 'text-amber-700';
    },
    quoted(text) {
      return `«${text}»`;
    },
    date(value) {
      return value ? new Date(value).toLocaleDateString() : '';
    },
    async copy(url) {
      await copyTextToClipboard(url);
      useAlert(this.$t('SURVEYS.SEND.COPIED'));
    },
    done() {
      this.filling = false;
      this.sending = false;
      this.load();
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-4" data-test="contact-surveys-tab">
    <div class="flex flex-wrap items-center justify-between gap-2">
      <h3 class="m-0 text-base font-semibold">
        {{ t('TITLE') }}
        <span
          v-if="responses.length"
          class="text-sm font-normal text-slate-500"
        >
          · {{ t('COUNT', { n: responses.length }) }}
          <template v-if="average">
            · {{ $t('SURVEYS.OPINION.AVG', { avg: average }) }}
          </template>
        </span>
      </h3>
      <div class="flex flex-wrap gap-2">
        <woot-button
          v-if="surveys.length"
          size="small"
          variant="smooth"
          @click="sending = true"
        >
          {{ $t('SURVEYS.OPINION.SEND') }}
        </woot-button>
        <woot-button
          v-if="surveys.length"
          size="small"
          variant="smooth"
          @click="filling = true"
        >
          {{ $t('SURVEYS.OPINION.FILL') }}
        </woot-button>
        <woot-button
          v-if="responses.length"
          size="small"
          icon="wand"
          :is-loading="analyzing"
          data-test="analyze"
          @click="analyze"
        >
          {{ diagnosis ? t('ANALYZE_AGAIN') : t('ANALYZE') }}
        </woot-button>
      </div>
    </div>

    <woot-loading-state v-if="loading" :message="$t('SURVEYS.LOADING')" />

    <template v-else>
      <!-- El diagnóstico -->
      <section
        v-if="diagnosis"
        class="flex flex-col gap-2 p-4 border rounded-lg border-slate-100 dark:border-slate-700"
        data-test="diagnosis"
      >
        <div class="flex flex-wrap items-center gap-2">
          <span
            class="px-2 py-0.5 text-xs font-medium rounded-full"
            :class="statusClass"
          >
            {{ t(`STATUS.${diagnosis.status}`) }}
          </span>
          <span class="text-xs text-slate-500">
            {{
              t('MADE', { date: date(diagnosis.at), n: diagnosis.responses })
            }}
          </span>
          <span
            v-if="diagnosis.new_responses > 0"
            class="text-xs font-medium text-amber-700"
          >
            {{ t('NEW_SINCE', { n: diagnosis.new_responses }) }}
          </span>
        </div>
        <p class="m-0 text-sm">{{ diagnosis.summary }}</p>
        <div class="grid gap-3 md:grid-cols-2">
          <div v-if="diagnosis.likes && diagnosis.likes.length">
            <h4 class="m-0 mb-1 text-xs font-semibold text-green-700">
              {{ t('LIKES') }}
            </h4>
            <ul class="m-0 text-sm list-disc ltr:pl-4 rtl:pr-4">
              <li v-for="(item, i) in diagnosis.likes" :key="`l${i}`">
                {{ item }}
              </li>
            </ul>
          </div>
          <div v-if="diagnosis.dislikes && diagnosis.dislikes.length">
            <h4 class="m-0 mb-1 text-xs font-semibold text-red-600">
              {{ t('DISLIKES') }}
            </h4>
            <ul class="m-0 text-sm list-disc ltr:pl-4 rtl:pr-4">
              <li v-for="(item, i) in diagnosis.dislikes" :key="`d${i}`">
                {{ item }}
              </li>
            </ul>
          </div>
        </div>
        <p v-if="diagnosis.trend" class="m-0 text-sm">
          <strong>{{ t('TREND') }}:</strong> {{ diagnosis.trend }}
        </p>
        <div v-if="diagnosis.actions && diagnosis.actions.length">
          <h4 class="m-0 mb-1 text-xs font-semibold text-woot-700">
            {{ t('ACTIONS') }}
          </h4>
          <ol class="m-0 text-sm list-decimal ltr:pl-4 rtl:pr-4">
            <li v-for="(item, i) in diagnosis.actions" :key="`a${i}`">
              {{ item }}
            </li>
          </ol>
        </div>
        <p
          v-for="(quote, i) in diagnosis.quotes || []"
          :key="`q${i}`"
          class="m-0 text-xs italic text-slate-500"
        >
          {{ quoted(quote) }}
        </p>
      </section>
      <p v-else-if="responses.length" class="m-0 text-xs text-slate-500">
        {{ t('ANALYZE_HINT') }}
      </p>

      <!-- Las que se le mandaron y no contesta -->
      <div
        v-for="item in pending"
        :key="`p${item.id}`"
        class="flex items-center justify-between gap-2 px-3 py-2 text-sm rounded-md bg-slate-25 dark:bg-slate-800"
      >
        <span>
          {{ $t('SURVEYS.OPINION.PENDING') }}: {{ item.survey }} ·
          {{ date(item.created_at) }}
        </span>
        <button
          type="button"
          class="text-xs text-woot-600 hover:underline"
          @click="copy(item.url)"
        >
          {{ $t('SURVEYS.OPINION.COPY') }}
        </button>
      </div>

      <p v-if="!responses.length" class="m-0 text-sm text-slate-500">
        {{ $t('SURVEYS.OPINION.EMPTY') }}
      </p>

      <!-- Todas las que contestó, con sus respuestas -->
      <article
        v-for="response in responses"
        :key="response.id"
        class="border rounded-lg border-slate-100 dark:border-slate-700"
        data-test="survey-response"
      >
        <button
          type="button"
          class="flex flex-wrap items-center justify-between w-full gap-2 px-3 py-2 text-left"
          @click="toggle(response.id)"
        >
          <span class="text-sm">
            <span class="font-medium">{{ response.survey }}</span>
            <span class="text-slate-500">
              · {{ date(response.answered_at) }} ·
              {{ $t(`SURVEYS.CHANNELS.${response.channel}`) }}
            </span>
          </span>
          <span class="text-sm" :class="bandClass(response.band)">
            {{ score(response) }}
            {{ response.band ? $t(`SURVEYS.BANDS.${response.band}`) : '' }}
            <fluent-icon
              :icon="open[response.id] ? 'chevron-up' : 'chevron-down'"
              size="14"
              class="inline text-slate-400"
            />
          </span>
        </button>
        <p
          v-if="response.comment && !open[response.id]"
          class="px-3 pb-2 m-0 text-xs whitespace-pre-line text-slate-600"
        >
          {{ quoted(response.comment) }}
        </p>
        <div
          v-if="open[response.id]"
          class="px-3 pb-3 border-t border-slate-50 dark:border-slate-700"
        >
          <dl
            class="grid gap-x-4 gap-y-1 m-0 mt-2 text-sm md:grid-cols-[1fr_auto]"
          >
            <template v-for="row in rows(response)">
              <dt :key="`t${row.key}`" class="text-slate-600">
                {{ row.text }}
              </dt>
              <dd :key="`v${row.key}`" class="m-0 font-medium">
                {{ row.value }}
              </dd>
            </template>
          </dl>
          <p v-if="response.created_by" class="m-0 mt-2 text-xs text-slate-400">
            {{ $t('SURVEYS.OPINION.BY', { name: response.created_by }) }}
          </p>
          <router-link
            v-if="response.recovery_case_id"
            class="text-xs text-woot-600"
            :to="`/app/accounts/${$route.params.accountId}/tickets/${response.recovery_case_id}`"
          >
            {{ $t('SURVEYS.OPINION.RECOVERY') }}
          </router-link>
        </div>
      </article>
    </template>

    <SurveyFillModal
      v-if="filling"
      :surveys="surveys"
      :contact-id="contactId"
      @close="filling = false"
      @done="done"
    />
    <SurveySendModal
      v-if="sending"
      :surveys="surveys"
      :contact-id="contactId"
      @close="sending = false"
      @done="done"
    />
  </div>
</template>
