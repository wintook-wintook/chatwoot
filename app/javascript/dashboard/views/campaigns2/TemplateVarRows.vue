<!--
  Campañas (2026-12-16) — de dónde sale cada variable de una plantilla de WhatsApp, con su vista previa. Lo usan
  «Antes del evento» (EventReminders: brief.reminders.template_vars, con «La IA» y «Liga del evento») y «Si contestó y
  luego se calla» (CampaignWizard: touches.template_vars, como la plantilla del primer mensaje).
  Si una variable no tiene regla, arranca con la idea de `guess` (y se guarda así, para que lo que se ve sea lo que sale).

    <TemplateVarRows :template="{ name, body }" :rules="rules" :sources="['contact_first_name', 'ai', 'text']"
                     :samples="samples" :guess="(variable, index) => 'ai'" @update:rules="…" />
-->
<script>
import { templateVariables, fillTemplate } from './campaignFlow';

export default {
  name: 'TemplateVarRows',
  props: {
    template: { type: Object, required: true },
    rules: { type: Object, default: () => ({}) },
    sources: { type: Array, required: true },
    samples: { type: Object, default: () => ({}) },
    guess: { type: Function, required: true },
  },
  emits: ['update:rules'],
  computed: {
    variables() {
      return templateVariables(this.template.body);
    },
    full() {
      return Object.fromEntries(
        this.variables.map((variable, i) => [
          variable,
          this.rules[variable] || { source: this.guess(variable, i), text: '' },
        ])
      );
    },
    previewSamples() {
      return {
        ...this.samples,
        ai: this.$t('CAMPAIGNS2.FLOW.SOURCES_SAMPLE.ai'),
      };
    },
    preview() {
      return fillTemplate(this.template.body, this.full, this.previewSamples);
    },
  },
  watch: {
    'template.name': {
      immediate: true,
      handler() {
        if (this.variables.some(variable => !this.rules[variable])) {
          this.$emit('update:rules', { ...this.rules, ...this.full });
        }
      },
    },
  },
  methods: {
    varLabel(variable) {
      return `{{${variable}}}`;
    },
    ruleOf(variable) {
      return this.full[variable];
    },
    // Las de la lista y la que ya tenga puesta.
    sourcesFor(variable) {
      const now = this.ruleOf(variable).source;
      return now && !this.sources.includes(now)
        ? [now, ...this.sources]
        : this.sources;
    },
    label(source) {
      return this.$t(`CAMPAIGNS2.FLOW.SOURCES.${source}`);
    },
    isText(variable) {
      return (this.ruleOf(variable).source || 'text') === 'text';
    },
    emptyText(variable) {
      return (
        this.isText(variable) && !(this.ruleOf(variable).text || '').trim()
      );
    },
    setRule(variable, change) {
      this.$emit('update:rules', {
        ...this.full,
        [variable]: { ...this.ruleOf(variable), ...change },
      });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-1" data-test="template-vars">
    <p
      class="m-0 text-xs rounded-md p-2 bg-slate-25 dark:bg-slate-800 text-slate-700 dark:text-slate-200"
    >
      <span class="whitespace-pre-line">{{ preview }}</span>
    </p>
    <div
      v-for="variable in variables"
      :key="variable"
      class="grid grid-cols-1 gap-1 sm:grid-cols-[auto_1fr_1fr] sm:items-center"
    >
      <code class="text-xs">{{ varLabel(variable) }}</code>
      <select
        class="!mb-0"
        :value="ruleOf(variable).source"
        @change="setRule(variable, { source: $event.target.value })"
      >
        <option v-for="src in sourcesFor(variable)" :key="src" :value="src">
          {{ label(src) }}
        </option>
      </select>
      <input
        v-if="isText(variable)"
        type="text"
        class="!mb-0"
        maxlength="200"
        :value="ruleOf(variable).text"
        :placeholder="$t('CAMPAIGNS2.FLOW.FIXED_TEXT')"
        @input="setRule(variable, { text: $event.target.value })"
      />
      <span
        v-if="emptyText(variable)"
        class="text-xs text-amber-700 sm:col-start-2 sm:col-span-2"
        data-test="var-empty"
      >
        {{ $t('CAMPAIGNS2.FLOW.FIXED_TEXT_EMPTY') }}
      </span>
    </div>
  </div>
</template>
