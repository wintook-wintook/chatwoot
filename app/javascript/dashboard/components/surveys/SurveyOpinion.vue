<!--
  Plan-Encuestas — «Opinión» en la ficha del cliente, la organización o el caso: lo que ha contestado (con su banda,
  comentario y caso de recuperación), lo que se le mandó y no contesta (copiar su liga) y, con un cliente, «Mandar
  encuesta» y «Llenar con el cliente» (entrevista). Solo con el módulo Encuestas prendido.
-->
<script>
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import SurveysAPI from 'dashboard/api/surveys';
import SurveyFillModal from './SurveyFillModal.vue';
import SurveySendModal from './SurveySendModal.vue';

export default {
  name: 'SurveyOpinion',
  components: { SurveyFillModal, SurveySendModal },
  props: {
    contactId: { type: [Number, String], default: null },
    organizationId: { type: [Number, String], default: null },
    caseTicketId: { type: [Number, String], default: null },
  },
  data() {
    return {
      responses: [],
      pending: [],
      surveys: [],
      filling: false,
      sending: false,
    };
  },
  computed: {
    enabled() {
      return this.$store.getters['accounts/hasCapability'](
        Number(this.$route.params.accountId),
        'surveys'
      );
    },
    average() {
      const values = this.responses.map(r => r.csat).filter(v => v);
      if (!values.length) return null;
      return (values.reduce((a, b) => a + b, 0) / values.length).toFixed(1);
    },
  },
  watch: {
    contactId() {
      this.load();
    },
  },
  mounted() {
    if (this.enabled) this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`SURVEYS.${key}`, params);
    },
    async load() {
      const params = {
        contact_id: this.contactId || undefined,
        organization_id: this.organizationId || undefined,
        case_ticket_id: this.caseTicketId || undefined,
      };
      const { data } = await SurveysAPI.responses(params);
      this.responses = data.responses;
      this.pending = data.pending;
      if (this.contactId && !this.surveys.length) {
        const list = await SurveysAPI.list();
        this.surveys = list.data.surveys.filter(s => s.active);
      }
    },
    async copy(url) {
      await copyTextToClipboard(url);
      useAlert(this.t('SEND.COPIED'));
    },
    quoted(text) {
      return `«${text}»`;
    },
    score(response) {
      if (response.nps !== null) return `NPS ${response.nps}`;
      if (response.csat) return `${response.csat} / 5`;
      return '';
    },
    bandClass(band) {
      if (['promoter', 'good'].includes(band)) return 'text-green-700';
      if (['detractor', 'bad'].includes(band)) return 'text-red-600';
      return 'text-amber-700';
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
  <section v-if="enabled" class="flex flex-col gap-2">
    <h3 class="m-0 text-sm font-semibold">
      {{ t('OPINION.TITLE') }}
      <span v-if="average" class="ml-1 text-xs font-normal text-slate-500">
        {{ t('OPINION.AVG', { avg: average }) }}
      </span>
    </h3>
    <div v-if="contactId && surveys.length" class="flex flex-wrap gap-1">
      <woot-button size="tiny" variant="smooth" @click="sending = true">
        {{ t('OPINION.SEND') }}
      </woot-button>
      <woot-button size="tiny" variant="smooth" @click="filling = true">
        {{ t('OPINION.FILL') }}
      </woot-button>
    </div>

    <div
      v-for="item in pending"
      :key="`p${item.id}`"
      class="flex items-center justify-between gap-2 text-xs text-slate-500"
    >
      <span>{{ t('OPINION.PENDING') }}: {{ item.survey }}</span>
      <button
        type="button"
        class="text-woot-600 hover:underline"
        @click="copy(item.url)"
      >
        {{ t('OPINION.COPY') }}
      </button>
    </div>

    <p v-if="!responses.length" class="m-0 text-xs text-slate-500">
      {{ t('OPINION.EMPTY') }}
    </p>
    <div
      v-for="response in responses"
      :key="response.id"
      class="py-1 text-xs border-b border-slate-50 dark:border-slate-700"
    >
      <p class="m-0">
        <span class="font-medium">{{ response.survey }}</span>
        · {{ new Date(response.answered_at).toLocaleDateString() }} ·
        <span :class="bandClass(response.band)">
          {{ score(response) }}
          {{ response.band ? t(`BANDS.${response.band}`) : '' }}
        </span>
        <span class="text-slate-400">
          · {{ t(`CHANNELS.${response.channel}`) }}
        </span>
      </p>
      <p v-if="response.comment" class="m-0 whitespace-pre-line text-slate-600">
        {{ quoted(response.comment) }}
      </p>
      <p v-if="response.created_by" class="m-0 text-slate-400">
        {{ t('OPINION.BY', { name: response.created_by }) }}
      </p>
      <router-link
        v-if="response.recovery_case_id"
        class="text-woot-600"
        :to="`/app/accounts/${$route.params.accountId}/tickets/${response.recovery_case_id}`"
      >
        {{ t('OPINION.RECOVERY') }}
      </router-link>
    </div>

    <SurveyFillModal
      v-if="filling"
      :surveys="surveys"
      :contact-id="Number(contactId)"
      :case-ticket-id="caseTicketId ? Number(caseTicketId) : null"
      @close="filling = false"
      @done="done"
    />
    <SurveySendModal
      v-if="sending"
      :surveys="surveys"
      :contact-id="Number(contactId)"
      :case-ticket-id="caseTicketId ? Number(caseTicketId) : null"
      @close="sending = false"
      @done="done"
    />
  </section>
</template>
