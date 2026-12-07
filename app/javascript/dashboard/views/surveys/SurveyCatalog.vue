<!--
  Plan-Encuestas — Catálogos › Encuestas (módulo surveys): las encuestas con sus respuestas, «Nueva» desde plantilla o en
  blanco, el editor (SurveyEditor) y las reglas para no cansar a los clientes (solo el Administrador las cambia).
-->
<script>
import { useAlert } from 'dashboard/composables';
import SurveysAPI from 'dashboard/api/surveys';
import SurveyEditor from './SurveyEditor.vue';

export default {
  name: 'SurveyCatalog',
  components: { SurveyEditor },
  data() {
    return {
      loading: true,
      surveys: [],
      presets: [],
      events: [],
      canEdit: false,
      settings: { max: 2, days: 30, skip_open_cases: true },
      editing: null,
      choosing: false,
    };
  },
  computed: {
    isAdmin() {
      return this.$store.getters.getCurrentRole === 'administrator';
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`SURVEYS.${key}`, params);
    },
    async load() {
      this.loading = true;
      try {
        const { data } = await SurveysAPI.list();
        this.surveys = data.surveys;
        this.presets = data.presets;
        this.events = data.events;
        this.canEdit = data.can_edit;
        this.settings = data.settings;
      } finally {
        this.loading = false;
      }
    },
    async fromPreset(preset) {
      try {
        const { data } = await SurveysAPI.createFromPreset(preset.preset);
        this.choosing = false;
        await this.load();
        this.editing = this.surveys.find(s => s.id === data.survey.id);
      } catch (error) {
        useAlert(this.errorText(error));
      }
    },
    blank() {
      this.choosing = false;
      this.editing = {
        id: null,
        name: '',
        description: '',
        active: true,
        questions: [{ key: 'q1', type: 'rating', text: '', required: true }],
        settings: {},
        triggers: [],
      };
    },
    async remove(survey) {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t('DELETE_CONFIRM'))) return;
      await SurveysAPI.remove(survey.id);
      this.load();
    },
    async saveSettings() {
      try {
        const { data } = await SurveysAPI.saveSettings(this.settings);
        this.settings = data.settings;
        useAlert(this.t('SAVED'));
      } catch (error) {
        useAlert(this.errorText(error));
      }
    },
    onSaved() {
      this.editing = null;
      this.load();
    },
    errorText(error) {
      return (
        (error && error.response && error.response.data.error) ||
        this.t('ERROR')
      );
    },
    eventLabels(survey) {
      return (survey.triggers || [])
        .filter(trigger => trigger.active)
        .map(trigger => this.t(`EVENTS.${trigger.event}`));
    },
  },
};
</script>

<template>
  <div class="flex flex-col w-full h-full gap-4 p-6 overflow-y-auto">
    <header class="flex flex-wrap items-start justify-between gap-3">
      <div>
        <h1 class="m-0 text-xl font-bold">{{ t('TITLE') }}</h1>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{ t('SUBTITLE') }}
        </p>
      </div>
      <woot-button v-if="canEdit" icon="add" @click="choosing = !choosing">
        {{ t('NEW') }}
      </woot-button>
    </header>

    <!-- Nueva: plantillas o en blanco -->
    <div
      v-if="choosing"
      class="grid gap-2 p-4 bg-white border rounded-lg sm:grid-cols-2 lg:grid-cols-3 border-slate-100 dark:bg-slate-800 dark:border-slate-700"
    >
      <button
        v-for="preset in presets"
        :key="preset.preset"
        type="button"
        class="p-3 text-left border rounded-lg border-slate-100 hover:border-woot-400 dark:border-slate-700"
        @click="fromPreset(preset)"
      >
        <span class="block text-sm font-medium">{{ preset.name }}</span>
        <span class="block text-xs text-slate-500">{{ preset.for }}</span>
      </button>
      <button
        type="button"
        class="p-3 text-left border border-dashed rounded-lg border-slate-200 hover:border-woot-400"
        @click="blank"
      >
        <span class="block text-sm font-medium">{{ t('BLANK') }}</span>
      </button>
    </div>

    <p v-if="loading" class="text-sm text-slate-500">{{ t('LOADING') }}</p>
    <p v-else-if="!surveys.length" class="text-sm text-slate-500">
      {{ t('EMPTY') }}
    </p>

    <div
      v-for="survey in surveys"
      :key="survey.id"
      class="flex flex-wrap items-start justify-between gap-3 p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
    >
      <div class="min-w-0">
        <p class="m-0 font-medium">
          {{ survey.name }}
          <span v-if="!survey.active" class="ml-1 text-xs text-slate-400">
            {{ t('INACTIVE') }}
          </span>
        </p>
        <p class="m-0 text-xs text-slate-500">
          {{ t('RESPONSES', { n: survey.responses }) }} ·
          {{ t('QUESTIONS_COUNT', { n: survey.questions.length }) }} ·
          {{ eventLabels(survey).join(' · ') || t('WHEN.NONE') }}
        </p>
      </div>
      <div class="flex gap-2">
        <woot-button size="small" variant="smooth" @click="editing = survey">
          {{ t('EDIT') }}
        </woot-button>
        <woot-button
          v-if="canEdit"
          size="small"
          variant="clear"
          color-scheme="alert"
          @click="remove(survey)"
        >
          {{ t('DELETE') }}
        </woot-button>
      </div>
    </div>

    <!-- Para no cansar a los clientes -->
    <section
      class="p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
    >
      <h2 class="m-0 mb-2 text-base font-semibold">
        {{ t('SETTINGS.TITLE') }}
      </h2>
      <div class="flex flex-wrap items-end gap-3">
        <label class="text-sm">
          {{ t('SETTINGS.MAX') }}
          <input
            v-model.number="settings.max"
            type="number"
            min="1"
            max="20"
            class="!w-24 !mb-0"
            :disabled="!isAdmin"
          />
        </label>
        <label class="text-sm">
          {{ t('SETTINGS.DAYS') }}
          <input
            v-model.number="settings.days"
            type="number"
            min="1"
            max="365"
            class="!w-24 !mb-0"
            :disabled="!isAdmin"
          />
        </label>
        <label class="flex items-center gap-2 text-sm">
          <input
            v-model="settings.skip_open_cases"
            type="checkbox"
            :disabled="!isAdmin"
          />
          {{ t('SETTINGS.SKIP_OPEN') }}
        </label>
        <woot-button v-if="isAdmin" size="small" @click="saveSettings">
          {{ t('SAVE') }}
        </woot-button>
      </div>
    </section>

    <SurveyEditor
      v-if="editing"
      :survey="editing"
      :events="events"
      :can-edit="canEdit"
      @close="editing = null"
      @saved="onSaved"
    />
  </div>
</template>
