<!--
  Campaña con IA · Conseguir prospectos por CORREO — «Botones del correo» (2026-12-15, TrackingCampaigns::EmailChoices):
    book    «Agendar mi cita»  → la página de reservas del tipo de cita (necesita un tipo público, Agenda avanzada)
    doubts  «Tengo dudas»      → la conversación pasa a una persona o equipo y la campaña deja de escribirle
    no      «No me interesa»   → le pregunta: por ahora no (solo deja esta campaña) o ya no quiere correos (baja)
  v-model (value / input): brief.email_choices { book, doubts, no, texts: { book, doubts, no }, user_id, team_id }
  appointmentType: el tipo de cita elegido arriba (o null), para decir si la página de reservas está lista.
-->
<script>
const CHOICES = ['book', 'doubts', 'no'];

export default {
  name: 'EmailChoices',
  props: {
    value: { type: Object, default: null },
    appointmentType: { type: Object, default: null },
    users: { type: Array, default: () => [] },
    teams: { type: Array, default: () => [] },
  },
  emits: ['input'],
  computed: {
    choices() {
      return CHOICES;
    },
    current() {
      return this.value || {};
    },
    texts() {
      return this.current.texts || {};
    },
    // El botón de agendar solo sale con un tipo de cita en la página de reservas.
    bookProblem() {
      if (!this.appointmentType) return this.t('BOOK_NO_TYPE');
      if (!this.appointmentType.public)
        return this.t('BOOK_NOT_PUBLIC', { name: this.appointmentType.name });
      return '';
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CAMPAIGNS2.EMAIL_CHOICES.${key}`, params);
    },
    set(changes) {
      this.$emit('input', { ...this.current, ...changes });
    },
    setText(choice, text) {
      this.set({ texts: { ...this.texts, [choice]: text } });
    },
    hint(choice) {
      if (choice !== 'book') return this.t(`HINTS.${choice}`);
      return this.bookProblem
        ? this.t('HINTS.book_any')
        : this.t('HINTS.book', { name: this.appointmentType.name });
    },
  },
};
</script>

<template>
  <section
    class="flex flex-col gap-3 p-3 border rounded-md border-slate-100 dark:border-slate-700"
    data-test="email-choices"
  >
    <div>
      <span class="font-semibold text-sm">{{ t('TITLE') }}</span>
      <span class="block text-xs text-slate-500">{{ t('ABOUT') }}</span>
    </div>
    <div
      v-for="c in choices"
      :key="c"
      class="flex flex-col gap-1"
      :data-test="`email-choice-${c}`"
    >
      <label class="flex items-start gap-2 mb-0 text-sm cursor-pointer">
        <input
          type="checkbox"
          class="!m-0 mt-1"
          :checked="current[c] === true"
          :data-test="`email-choice-${c}-on`"
          @change="set({ [c]: $event.target.checked })"
        />
        <span>
          <span class="font-medium">{{ t(`NAMES.${c}`) }}</span>
          <span class="block text-xs text-slate-500">{{ hint(c) }}</span>
          <span
            v-if="c === 'book' && current.book && bookProblem"
            class="block text-xs text-amber-700"
            data-test="email-choice-book-problem"
          >
            {{ bookProblem }}
          </span>
        </span>
      </label>
      <div v-if="current[c]" class="flex flex-col gap-2 pl-6">
        <label class="flex flex-col gap-1 mb-0 text-xs">
          <span class="text-slate-600">{{ t('BUTTON_TEXT') }}</span>
          <input
            :value="texts[c] || ''"
            type="text"
            maxlength="40"
            class="!mb-0"
            :placeholder="t(`NAMES.${c}`)"
            @input="setText(c, $event.target.value)"
          />
        </label>
        <div
          v-if="c === 'doubts'"
          class="grid grid-cols-1 gap-2 sm:grid-cols-2"
          data-test="email-choice-doubts-who"
        >
          <select
            class="!mb-0"
            :value="current.user_id || ''"
            @change="set({ user_id: $event.target.value || null })"
          >
            <option value="">{{ t('NO_PERSON') }}</option>
            <option v-for="u in users" :key="u.id" :value="u.id">
              {{ u.name }}
            </option>
          </select>
          <select
            class="!mb-0"
            :value="current.team_id || ''"
            @change="set({ team_id: $event.target.value || null })"
          >
            <option value="">{{ t('NO_TEAM') }}</option>
            <option v-for="x in teams" :key="x.id" :value="x.id">
              {{ x.name }}
            </option>
          </select>
          <span class="text-xs text-slate-500 sm:col-span-2">
            {{ t('DOUBTS_WHO_HINT') }}
          </span>
        </div>
      </div>
    </div>
  </section>
</template>
