<!--
  Plan-Encuestas — el editor de una encuesta, en pestañas: Preguntas · Cuándo se manda · Qué pasa después · Liga y QR.
  Guardar manda la encuesta (y, si ya existe, la lista completa de disparadores).
-->
<script>
import { useAlert } from 'dashboard/composables';
import SurveysAPI from 'dashboard/api/surveys';
import CaseTypesAPI from 'dashboard/api/caseTypes';
import SurveyQuestions from './SurveyQuestions.vue';
import SurveyTriggers from './SurveyTriggers.vue';
import SurveyAfter from './SurveyAfter.vue';
import SurveyShare from './SurveyShare.vue';

const TABS = ['QUESTIONS', 'WHEN', 'AFTER', 'SHARE'];
const clone = value => JSON.parse(JSON.stringify(value));

export default {
  name: 'SurveyEditor',
  components: { SurveyQuestions, SurveyTriggers, SurveyAfter, SurveyShare },
  props: {
    survey: { type: Object, required: true },
    events: { type: Array, default: () => [] },
    canEdit: { type: Boolean, default: false },
  },
  emits: ['close', 'saved'],
  data() {
    const draft = clone(this.survey);
    draft.settings = draft.settings || {};
    draft.settings.low = draft.settings.low || {};
    draft.settings.promoter = draft.settings.promoter || {};
    return {
      draft,
      triggers: clone(this.survey.triggers || []),
      tab: 'QUESTIONS',
      tabs: TABS,
      caseTypes: [],
      saving: false,
    };
  },
  mounted() {
    CaseTypesAPI.getAll().then(({ data }) => {
      this.caseTypes = (data.case_types || []).filter(type => !type.retired);
    });
    this.$store.dispatch('agents/get');
  },
  methods: {
    t(key, params) {
      return this.$t(`SURVEYS.${key}`, params);
    },
    async save() {
      this.saving = true;
      try {
        const payload = {
          name: this.draft.name,
          description: this.draft.description,
          active: this.draft.active,
          questions: this.draft.questions,
          settings: this.draft.settings,
        };
        const { data } = this.draft.id
          ? await SurveysAPI.update(this.draft.id, payload)
          : await SurveysAPI.create(payload);
        await SurveysAPI.saveTriggers(data.survey.id, this.triggers);
        useAlert(this.t('SAVED'));
        this.$emit('saved');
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
  <div
    class="fixed inset-0 z-50 flex justify-end bg-slate-900/40"
    @click.self="$emit('close')"
  >
    <div
      class="flex flex-col w-full h-full max-w-3xl bg-white shadow-xl dark:bg-slate-900"
    >
      <header
        class="flex items-center justify-between gap-3 p-4 border-b border-slate-100 dark:border-slate-700"
      >
        <input
          v-model="draft.name"
          type="text"
          class="!mb-0 text-lg font-semibold"
          :placeholder="t('FIELDS.NAME')"
          :disabled="!canEdit"
        />
        <woot-button variant="clear" @click="$emit('close')">
          {{ t('CLOSE') }}
        </woot-button>
      </header>

      <nav
        class="flex gap-1 px-4 pt-2 border-b border-slate-100 dark:border-slate-700"
      >
        <button
          v-for="key in tabs"
          :key="key"
          type="button"
          class="px-3 py-2 text-sm border-b-2"
          :class="
            tab === key
              ? 'border-woot-500 text-woot-600 font-medium'
              : 'border-transparent text-slate-500'
          "
          @click="tab = key"
        >
          {{ t(`TABS.${key}`) }}
        </button>
      </nav>

      <div class="flex-1 p-4 overflow-y-auto">
        <SurveyQuestions
          v-if="tab === 'QUESTIONS'"
          :draft="draft"
          :can-edit="canEdit"
        />
        <SurveyTriggers
          v-else-if="tab === 'WHEN'"
          :triggers="triggers"
          :events="events"
          :case-types="caseTypes"
          :can-edit="canEdit"
        />
        <SurveyAfter
          v-else-if="tab === 'AFTER'"
          :settings="draft.settings"
          :case-types="caseTypes"
          :can-edit="canEdit"
        />
        <SurveyShare v-else :survey="survey" />
      </div>

      <footer
        v-if="canEdit"
        class="flex justify-end gap-2 p-4 border-t border-slate-100 dark:border-slate-700"
      >
        <woot-button variant="clear" @click="$emit('close')">
          {{ t('CANCEL') }}
        </woot-button>
        <woot-button :is-loading="saving" @click="save">
          {{ t('SAVE') }}
        </woot-button>
      </footer>
    </div>
  </div>
</template>
