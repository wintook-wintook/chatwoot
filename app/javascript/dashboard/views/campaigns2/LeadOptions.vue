<!--
  Campaña con IA · Conseguir prospectos (2026-12-17) — en «Cuando le interesa», dos casillas que se juntan con la cita:
    ask          hacerle hasta 4 preguntas (las escribe el usuario), solo después de que mostró interés
    opportunity  crear la oportunidad con lo que contestó (tipo y a quién se asigna)
  v-model (value / input): brief.lead { ask, questions, opportunity, case_type_id, user_id } (TrackingCampaigns::LeadOptions).
  Una campaña de antes no lo trae: las dos casillas salen apagadas.
-->
<script>
export const MAX_QUESTIONS = 4;

export default {
  name: 'LeadOptions',
  props: {
    value: { type: Object, default: null },
    // Los tipos de oportunidad de venta (case_class commercial): sin ninguno no se puede crear.
    types: { type: Array, default: () => [] },
    users: { type: Array, default: () => [] },
  },
  emits: ['input'],
  computed: {
    lead() {
      return this.value || {};
    },
    // Siempre un renglón donde escribir.
    questions() {
      const list = this.lead.questions || [];
      return list.length ? list : [''];
    },
    canAdd() {
      return this.questions.length < MAX_QUESTIONS;
    },
    noQuestions() {
      return !this.questions.some(q => (q || '').trim());
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CAMPAIGNS2.APPT_FLOW.LEAD.${key}`, params);
    },
    set(changes) {
      this.$emit('input', { ...this.lead, ...changes });
    },
    setQuestion(index, text) {
      this.set({
        questions: this.questions.map((q, i) => (i === index ? text : q)),
      });
    },
    removeQuestion(index) {
      this.set({ questions: this.questions.filter((q, i) => i !== index) });
    },
    boxClass(on) {
      return on
        ? 'border-woot-400 bg-woot-25/40 dark:bg-woot-900/10'
        : 'border-slate-100 dark:border-slate-700';
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <section
      class="flex flex-col gap-2 p-3 border rounded-md"
      :class="boxClass(lead.ask)"
    >
      <label class="flex items-start gap-2 mb-0 text-sm cursor-pointer">
        <input
          type="checkbox"
          class="!m-0 mt-1"
          :checked="!!lead.ask"
          data-test="lead-ask"
          @change="set({ ask: !lead.ask })"
        />
        <span>
          <span class="font-semibold">{{ t('ASK') }}</span>
          <span class="block text-xs text-slate-500">{{ t('ASK_ABOUT') }}</span>
        </span>
      </label>
      <template v-if="lead.ask">
        <div
          v-for="(q, i) in questions"
          :key="i"
          class="flex items-center gap-2"
        >
          <span class="w-4 text-xs text-right text-slate-500">{{ i + 1 }}</span>
          <input
            :value="q"
            type="text"
            maxlength="160"
            class="!mb-0 flex-1"
            :placeholder="t('ASK_PLACEHOLDER')"
            data-test="lead-question"
            @input="setQuestion(i, $event.target.value)"
          />
          <button
            v-if="questions.length > 1"
            type="button"
            class="px-2 text-slate-500 hover:text-red-600"
            :title="t('REMOVE')"
            :aria-label="t('REMOVE')"
            data-test="lead-question-remove"
            @click="removeQuestion(i)"
          >
            <fluent-icon icon="dismiss" size="14" />
          </button>
        </div>
        <button
          v-if="canAdd"
          type="button"
          class="self-start text-xs font-medium text-woot-600"
          data-test="lead-question-add"
          @click="set({ questions: [...questions, ''] })"
        >
          {{ t('ADD') }}
        </button>
        <p
          v-if="noQuestions"
          class="m-0 text-xs text-amber-700"
          data-test="lead-no-questions"
        >
          {{ t('NO_QUESTIONS') }}
        </p>
        <p class="m-0 text-xs text-slate-500">{{ t('ASK_HINT') }}</p>
      </template>
    </section>
    <section
      class="flex flex-col gap-2 p-3 border rounded-md"
      :class="boxClass(lead.opportunity)"
    >
      <label
        class="flex items-start gap-2 mb-0 text-sm"
        :class="
          types.length || lead.opportunity
            ? 'cursor-pointer'
            : 'opacity-60 cursor-not-allowed'
        "
      >
        <input
          type="checkbox"
          class="!m-0 mt-1"
          :checked="!!lead.opportunity"
          :disabled="!types.length && !lead.opportunity"
          data-test="lead-opportunity"
          @change="set({ opportunity: !lead.opportunity })"
        />
        <span>
          <span class="font-semibold">{{ t('OPPORTUNITY') }}</span>
          <span class="block text-xs text-slate-500">
            {{ t('OPPORTUNITY_ABOUT') }}
          </span>
          <span v-if="!types.length" class="block text-xs text-amber-700">
            {{ t('NO_TYPES') }}
          </span>
        </span>
      </label>
      <div
        v-if="lead.opportunity && types.length"
        class="grid grid-cols-1 gap-2 sm:grid-cols-2"
      >
        <label class="block mb-0">
          <span class="field-label">{{ t('TYPE') }}</span>
          <select
            class="!mb-0"
            :value="lead.case_type_id || types[0].id"
            data-test="lead-type"
            @change="set({ case_type_id: Number($event.target.value) })"
          >
            <option v-for="x in types" :key="x.id" :value="x.id">
              {{ x.name }}
            </option>
          </select>
        </label>
        <label class="block mb-0">
          <span class="field-label">{{ t('SELLER') }}</span>
          <select
            class="!mb-0"
            :value="lead.user_id || ''"
            data-test="lead-seller"
            @change="set({ user_id: Number($event.target.value) || null })"
          >
            <option value="">{{ t('SELLER_AUTO') }}</option>
            <option v-for="u in users" :key="u.id" :value="u.id">
              {{ u.name }}
            </option>
          </select>
        </label>
      </div>
    </section>
  </div>
</template>
