<!--
  Plan-Encuestas — llenar una encuesta con el cliente (entrevista): las preguntas con sus botones; «solo si la anterior
  salió baja» se respeta. Guarda con el canal «entrevista» y quién la llenó.
-->
<script>
import { useAlert } from 'dashboard/composables';
import { mapGetters } from 'vuex';
import SurveysAPI from 'dashboard/api/surveys';

const RANGES = { nps: [0, 10], rating: [1, 5], ces: [1, 7] };

export default {
  name: 'SurveyFillModal',
  props: {
    surveys: { type: Array, required: true },
    contactId: { type: Number, required: true },
    caseTicketId: { type: Number, default: null },
  },
  emits: ['close', 'done'],
  data() {
    return {
      surveyId: (this.surveys[0] || {}).id,
      answers: {},
      saving: false,
    };
  },
  computed: {
    ...mapGetters({ users: 'agents/getAgents' }),
    survey() {
      return (
        this.surveys.find(s => s.id === this.surveyId) || { questions: [] }
      );
    },
    visible() {
      return this.survey.questions.filter(q => this.asked(q));
    },
  },
  mounted() {
    this.$store.dispatch('agents/get');
  },
  methods: {
    t(key, params) {
      return this.$t(`SURVEYS.${key}`, params);
    },
    range(type) {
      const [from, to] = RANGES[type];
      return Array.from({ length: to - from + 1 }, (_v, i) => from + i);
    },
    asked(question) {
      if (!question.show_if) return true;
      const value = this.answers[question.show_if.key];
      return value !== undefined && Number(value) < question.show_if.below;
    },
    pick(key, value) {
      this.$set(this.answers, key, value);
    },
    async save() {
      this.saving = true;
      try {
        await SurveysAPI.answer({
          surveyId: this.surveyId,
          contactId: this.contactId,
          caseTicketId: this.caseTicketId,
          answers: this.answers,
        });
        useAlert(this.t('FILL.SAVED'));
        this.$emit('done');
      } catch (error) {
        useAlert(
          (error && error.response && error.response.data.error) ||
            this.t('ERROR')
        );
      } finally {
        this.saving = false;
      }
    },
  },
};
</script>

<template>
  <woot-modal show :on-close="() => $emit('close')">
    <div class="flex flex-col gap-4 p-6">
      <h2 class="m-0 text-lg font-semibold">{{ t('FILL.TITLE') }}</h2>
      <select v-model.number="surveyId" class="!mb-0" @change="answers = {}">
        <option v-for="s in surveys" :key="s.id" :value="s.id">
          {{ s.name }}
        </option>
      </select>
      <div v-for="q in visible" :key="q.key" class="flex flex-col gap-1">
        <span class="text-sm font-medium">{{ q.text }}</span>
        <div
          v-if="['nps', 'rating', 'ces'].includes(q.type)"
          class="flex flex-wrap gap-1"
        >
          <button
            v-for="n in range(q.type)"
            :key="n"
            type="button"
            class="w-9 h-9 text-sm border rounded-md"
            :class="
              answers[q.key] === n
                ? 'bg-woot-500 text-white border-woot-500'
                : 'border-slate-200'
            "
            @click="pick(q.key, n)"
          >
            {{ n }}
          </button>
        </div>
        <div v-else-if="q.type === 'yesno'" class="flex gap-2">
          <woot-button
            size="small"
            :variant="answers[q.key] === 'yes' ? '' : 'smooth'"
            @click="pick(q.key, 'yes')"
          >
            {{ t('FILL.YES') }}
          </woot-button>
          <woot-button
            size="small"
            :variant="answers[q.key] === 'no' ? '' : 'smooth'"
            @click="pick(q.key, 'no')"
          >
            {{ t('FILL.NO') }}
          </woot-button>
        </div>
        <select
          v-else-if="q.type === 'choice'"
          :value="answers[q.key] || ''"
          class="!mb-0"
          @change="pick(q.key, $event.target.value)"
        >
          <option value="" />
          <option v-for="o in q.options" :key="o" :value="o">{{ o }}</option>
        </select>
        <select
          v-else-if="q.type === 'staff'"
          :value="answers[q.key] || ''"
          class="!mb-0"
          @change="pick(q.key, $event.target.value)"
        >
          <option value="" />
          <option v-for="u in users" :key="u.id" :value="u.id">
            {{ u.name }}
          </option>
        </select>
        <textarea
          v-else
          :value="answers[q.key] || ''"
          rows="2"
          class="!mb-0"
          @input="pick(q.key, $event.target.value)"
        />
      </div>
      <div class="flex justify-end gap-2">
        <woot-button variant="clear" @click="$emit('close')">
          {{ t('CANCEL') }}
        </woot-button>
        <woot-button :is-loading="saving" @click="save">
          {{ t('FILL.SAVE') }}
        </woot-button>
      </div>
    </div>
  </woot-modal>
</template>
