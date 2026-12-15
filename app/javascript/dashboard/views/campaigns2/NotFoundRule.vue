<!--
  Campaña con IA — una pregunta de «Cómo platica» con sus opciones (la primera, recomendada), como en los Agentes listos:
    not_found  «Si busca y no encuentra la respuesta»: Comunicar handoff | silent · las demás advisor | silent
    off_topic  «Si escribe algo que no tiene que ver»: redirect | answer
  v-model: la opción. Backend: Motor2::Functions::CampaignCommunicate y CampaignTalk.
-->
<script>
const CHOICES = {
  not_found: ['advisor', 'silent'],
  off_topic: ['redirect', 'answer'],
};
const COMMUNICATE_NOT_FOUND = ['handoff', 'silent'];

// Las opciones de esa pregunta en ese tipo (en Encuesta, si no sabe algo, siempre lo dice y sigue).
export const talkChoices = (rule, kind) => {
  if (rule !== 'not_found') return CHOICES[rule];
  if (kind === 'survey') return [];
  return kind === 'communicate' ? COMMUNICATE_NOT_FOUND : CHOICES.not_found;
};

export default {
  name: 'NotFoundRule',
  props: {
    value: { type: String, default: '' },
    rule: { type: String, default: 'not_found' },
    kind: { type: String, default: 'communicate' },
  },
  emits: ['input'],
  computed: {
    choices() {
      return talkChoices(this.rule, this.kind);
    },
    selected() {
      return this.choices.includes(this.value) ? this.value : this.choices[0];
    },
  },
  methods: {
    label(choice) {
      const key = this.rule === 'not_found' ? 'NOT_FOUND' : 'OFF_TOPIC';
      const own = `CAMPAIGNS2.TALK.${key}.${choice}`;
      return this.$t(
        this.kind === 'communicate' && choice === 'silent'
          ? `${own}_communicate`
          : own
      );
    },
  },
};
</script>

<template>
  <section
    class="flex flex-col gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-700"
    :data-test="rule.replace('_', '-')"
  >
    <p class="m-0 text-sm font-semibold">
      {{ $t(`READY_AGENTS.TALK.${rule}.QUESTION`) }}
    </p>
    <label
      v-for="(choice, index) in choices"
      :key="choice"
      class="flex items-start gap-2 mb-0 text-sm"
    >
      <input
        type="radio"
        class="!m-0 mt-1"
        :value="choice"
        :checked="selected === choice"
        @change="$emit('input', choice)"
      />
      <span>
        {{ label(choice) }}
        <span v-if="index === 0" class="text-xs text-slate-500">
          {{ $t('READY_AGENTS.TALK.RECOMMENDED') }}
        </span>
      </span>
    </label>
  </section>
</template>
