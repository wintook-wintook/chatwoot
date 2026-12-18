<!--
  Plan-Encuestas — las preguntas de la encuesta (Surveys::Questions): tipo, texto, obligatoria, qué cuenta como baja,
  opciones y «solo si la anterior salió baja». Edita draft en su lugar.
-->
<script>
/* eslint-disable vue/no-mutating-props -- edita en su lugar el borrador (copia) que es de SurveyEditor */
const TYPES = ['nps', 'rating', 'ces', 'yesno', 'choice', 'open', 'staff'];
const SCORED = { nps: 6, rating: 2, ces: 3 };

export default {
  name: 'SurveyQuestions',
  props: {
    draft: { type: Object, required: true },
    canEdit: { type: Boolean, default: false },
  },
  data() {
    return { types: TYPES };
  },
  methods: {
    t(key, params) {
      return this.$t(`SURVEYS.${key}`, params);
    },
    scored(question) {
      return Object.keys(SCORED).includes(question.type);
    },
    add() {
      const n = this.draft.questions.length + 1;
      this.draft.questions.push({
        key: `q${Date.now().toString(36)}`,
        type: 'open',
        text: '',
        required: n === 1,
      });
    },
    remove(index) {
      this.draft.questions.splice(index, 1);
    },
    move(index, step) {
      const list = this.draft.questions;
      const target = index + step;
      if (target < 0 || target >= list.length) return;
      const [item] = list.splice(index, 1);
      list.splice(target, 0, item);
    },
    optionsText(question) {
      return (question.options || []).join('\n');
    },
    setOptions(question, text) {
      this.$set(
        question,
        'options',
        text
          .split('\n')
          .map(line => line.trim())
          .filter(Boolean)
      );
    },
    // «Solo si la anterior salió baja»: depende de la pregunta con calificación de antes.
    previousScored(index) {
      return this.draft.questions
        .slice(0, index)
        .reverse()
        .find(q => this.scored(q));
    },
    toggleShowIf(question, index, on) {
      if (!on) {
        this.$delete(question, 'show_if');
        return;
      }
      const prev = this.previousScored(index);
      if (prev)
        this.$set(question, 'show_if', {
          key: prev.key,
          below: (prev.low || SCORED[prev.type]) + 1,
        });
    },
    // 2026-12-18: «Solo si en «…» contestó …»: las respuestas de las preguntas de sí/no u opciones de antes.
    answerRules(index) {
      return this.draft.questions
        .slice(0, index)
        .filter(q => ['yesno', 'choice'].includes(q.type) && q.text)
        .flatMap(q => {
          const answers =
            q.type === 'yesno'
              ? [
                  ['yes', this.t('Q.ANSWER_YES')],
                  ['no', this.t('Q.ANSWER_NO')],
                ]
              : (q.options || []).map(o => [o, o]);
          return answers.map(([value, label]) => ({
            value: `${q.key}::${value}`,
            label: this.t('Q.SHOW_IF_ANSWER', {
              question: q.text.slice(0, 40),
              answer: label,
            }),
          }));
        });
    },
    answerRule(question) {
      const rule = question.show_if;
      return rule && rule.equals ? `${rule.key}::${rule.equals}` : '';
    },
    setAnswerRule(question, value) {
      if (!value) {
        this.$delete(question, 'show_if');
        return;
      }
      const [key, ...rest] = value.split('::');
      this.$set(question, 'show_if', { key, equals: rest.join('::') });
    },
    setType(question, type) {
      question.type = type;
      if (this.scored(question)) this.$set(question, 'low', SCORED[type]);
      if (type === 'yesno') this.$set(question, 'low', 'no');
    },
  },
};
</script>

<template>
  <!-- eslint-disable vue/no-mutating-props -->
  <div class="flex flex-col gap-4">
    <label class="text-sm">
      {{ t('FIELDS.DESCRIPTION') }}
      <input
        v-model="draft.description"
        type="text"
        class="!mb-0"
        :disabled="!canEdit"
      />
    </label>
    <label class="text-sm">
      {{ t('FIELDS.INTRO') }}
      <textarea
        v-model="draft.settings.intro"
        rows="2"
        class="!mb-0"
        :disabled="!canEdit"
      />
    </label>

    <div
      v-for="(question, i) in draft.questions"
      :key="question.key"
      class="flex flex-col gap-2 p-3 border rounded-lg border-slate-100 dark:border-slate-700"
    >
      <div class="flex flex-wrap items-center gap-2">
        <span class="text-xs font-semibold text-slate-400">{{ i + 1 }}</span>
        <select
          :value="question.type"
          class="!mb-0 !w-auto text-sm"
          :disabled="!canEdit"
          @change="setType(question, $event.target.value)"
        >
          <option v-for="type in types" :key="type" :value="type">
            {{ t(`TYPES.${type}`) }}
          </option>
        </select>
        <label class="flex items-center gap-1 text-xs">
          <input
            v-model="question.required"
            type="checkbox"
            :disabled="!canEdit"
          />
          {{ t('Q.REQUIRED') }}
        </label>
        <span v-if="canEdit" class="flex gap-1 ml-auto">
          <woot-button
            size="tiny"
            variant="clear"
            icon="chevron-up"
            :title="t('Q.UP')"
            @click="move(i, -1)"
          />
          <woot-button
            size="tiny"
            variant="clear"
            icon="chevron-down"
            :title="t('Q.DOWN')"
            @click="move(i, 1)"
          />
          <woot-button
            size="tiny"
            variant="clear"
            color-scheme="alert"
            icon="dismiss"
            :title="t('Q.REMOVE')"
            @click="remove(i)"
          />
        </span>
      </div>
      <input
        v-model="question.text"
        type="text"
        class="!mb-0"
        :placeholder="t('Q.TEXT')"
        :disabled="!canEdit"
      />
      <label v-if="scored(question)" class="flex items-center gap-2 text-xs">
        {{ t('Q.LOW') }}
        <input
          v-model.number="question.low"
          type="number"
          class="!mb-0 !w-16"
          :disabled="!canEdit"
        />
        {{ t('Q.LOW_HINT') }}
      </label>
      <label
        v-if="question.type === 'yesno'"
        class="flex items-center gap-2 text-xs"
      >
        <input
          type="checkbox"
          :checked="question.low !== 'yes'"
          :disabled="!canEdit"
          @change="question.low = $event.target.checked ? 'no' : 'yes'"
        />
        {{ t('Q.LOW_YESNO') }}
      </label>
      <label v-if="question.type === 'choice'" class="text-xs">
        {{ t('Q.OPTIONS') }}
        <textarea
          :value="optionsText(question)"
          rows="3"
          class="!mb-0"
          :disabled="!canEdit"
          @change="setOptions(question, $event.target.value)"
        />
      </label>
      <label v-if="answerRules(i).length" class="text-xs">
        {{ t('Q.SHOW_IF_WHEN') }}
        <select
          class="!mb-0"
          :value="answerRule(question)"
          :disabled="!canEdit"
          @change="setAnswerRule(question, $event.target.value)"
        >
          <option value="">{{ t('Q.SHOW_IF_ALWAYS') }}</option>
          <option
            v-for="rule in answerRules(i)"
            :key="rule.value"
            :value="rule.value"
          >
            {{ rule.label }}
          </option>
        </select>
      </label>
      <label v-if="previousScored(i)" class="flex items-center gap-2 text-xs">
        <input
          type="checkbox"
          :checked="!!question.show_if"
          :disabled="!canEdit"
          @change="toggleShowIf(question, i, $event.target.checked)"
        />
        {{ t('Q.SHOW_IF') }}
      </label>
    </div>

    <woot-button
      v-if="canEdit"
      variant="smooth"
      icon="add"
      class="self-start"
      @click="add"
    >
      {{ t('Q.ADD') }}
    </woot-button>

    <label class="text-sm">
      {{ t('FIELDS.THANKS') }}
      <textarea
        v-model="draft.settings.thanks"
        rows="2"
        class="!mb-0"
        :disabled="!canEdit"
      />
    </label>
    <label class="flex items-center gap-2 text-sm">
      <input v-model="draft.active" type="checkbox" :disabled="!canEdit" />
      {{ t('FIELDS.ACTIVE') }}
    </label>
  </div>
</template>
