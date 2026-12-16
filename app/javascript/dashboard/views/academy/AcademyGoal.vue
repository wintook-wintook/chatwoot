<!--
  Academia Kontrolya — objetivo diario de «Mi capacitación» (2026-12-16, Academy::Goal).
  El usuario elige cuánto le dedica al día (15 min, 30 min recomendado, 1 h, 2 h o una sesión de 4 h). Se ve cuánto
  lleva hoy, su racha y su semana, «Lo de hoy» (lo siguiente que cabe en su tiempo, con descansos cada 50 min en
  sesiones largas) y «Para repasar» (módulos que estudió hace 3 a 14 días: «Ponme a prueba» con Dali).
  Emite: set (minutos), open ({ module_key, step_key }), quiz (texto para Dali).
-->
<script>
const T = 'ACADEMY.GOAL';

export default {
  name: 'AcademyGoal',
  props: {
    goal: { type: Object, required: true },
    busy: { type: Boolean, default: false },
  },
  emits: ['set', 'open', 'quiz'],
  data() {
    return { editing: false };
  },
  computed: {
    asking() {
      return !this.goal.chosen || this.editing;
    },
    streakText() {
      const n = this.goal.streak || 0;
      if (!n) return '';
      return n === 1 ? this.t('STREAK_ONE') : this.t('STREAK', { n });
    },
    weekMax() {
      const values = (this.goal.week || []).map(d => d.minutes);
      return Math.max(this.goal.minutes, ...values, 1);
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    pick(minutes) {
      this.editing = false;
      this.$emit('set', minutes);
    },
    kindLabel(item) {
      if (item.kind === 'exercise') return this.t('EXERCISE');
      if (item.kind === 'setup') return this.t('SETUP');
      return this.t('LESSON');
    },
    dayLabel(day) {
      const date = new Date(`${day.date}T12:00:00`);
      return date.toLocaleDateString(this.$i18n.locale || [], {
        weekday: 'narrow',
      });
    },
    barHeight(day) {
      return `${Math.max(4, Math.round((day.minutes / this.weekMax) * 32))}px`;
    },
  },
};
</script>

<template>
  <section
    class="p-4 mb-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
    data-test="academy-goal"
  >
    <!-- Elegir cuánto tiempo al día -->
    <div v-if="asking">
      <h2 class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100">
        {{ t('ASK') }}
      </h2>
      <p class="mt-1 mb-3 text-sm text-slate-600 dark:text-slate-300">
        {{ t('ASK_HINT') }}
      </p>
      <div class="flex flex-wrap gap-2">
        <woot-button
          v-for="minutes in goal.options"
          :key="minutes"
          size="small"
          :variant="goal.chosen && goal.minutes === minutes ? '' : 'smooth'"
          :is-loading="busy"
          :data-test="`goal-${minutes}`"
          @click="pick(minutes)"
        >
          {{ t(`OPTIONS.${minutes}`) }}
        </woot-button>
      </div>
    </div>

    <!-- Cómo va hoy -->
    <div v-else>
      <div class="flex flex-wrap items-center justify-between gap-3">
        <div class="min-w-0">
          <h2
            class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100"
          >
            {{ t('TITLE') }} · {{ t(`OPTIONS.${goal.minutes}`) }}
            <button
              type="button"
              class="ml-1 text-xs font-normal underline text-woot-600"
              @click="editing = true"
            >
              {{ t('CHANGE') }}
            </button>
          </h2>
          <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
            {{
              goal.met
                ? t('MET')
                : t('TODAY', { done: goal.today_minutes, goal: goal.minutes })
            }}
            <span v-if="streakText" class="ml-2">{{ streakText }}</span>
          </p>
        </div>
        <div
          class="flex items-end gap-1"
          :title="t('WEEK')"
          data-test="goal-week"
        >
          <span
            v-for="day in goal.week"
            :key="day.date"
            class="flex flex-col items-center gap-0.5"
          >
            <span
              class="block w-3 rounded-sm"
              :class="
                day.minutes >= goal.minutes
                  ? 'bg-green-500'
                  : day.minutes
                  ? 'bg-woot-300'
                  : 'bg-slate-100 dark:bg-slate-700'
              "
              :style="{ height: barHeight(day) }"
            />
            <span class="text-[10px] text-slate-400">{{ dayLabel(day) }}</span>
          </span>
        </div>
      </div>
      <div
        class="h-2 mt-2 overflow-hidden rounded-full bg-slate-100 dark:bg-slate-700"
      >
        <div
          class="h-full"
          :class="goal.met ? 'bg-green-500' : 'bg-woot-500'"
          :style="{ width: `${goal.percent}%` }"
        />
      </div>

      <!-- Lo de hoy -->
      <h3
        class="mt-4 mb-1 text-xs font-semibold uppercase text-slate-500 dark:text-slate-400"
      >
        {{ t('PLAN') }}
      </h3>
      <p v-if="goal.minutes >= 240" class="m-0 mb-1 text-xs text-slate-500">
        {{ t('LONG_SESSION') }}
      </p>
      <p v-if="!goal.plan.length" class="m-0 text-sm text-slate-600">
        {{ t('PLAN_EMPTY') }}
      </p>
      <ol class="m-0 list-none" data-test="goal-plan">
        <li
          v-for="(item, index) in goal.plan"
          :key="`${item.module_key || 'break'}-${item.step_key || index}`"
          class="py-1 text-sm"
        >
          <span v-if="item.kind === 'break'" class="text-slate-500">
            {{ t('BREAK', { n: item.minutes }) }}
          </span>
          <button
            v-else
            type="button"
            class="flex w-full gap-2 text-left hover:underline"
            @click="
              $emit('open', {
                module_key: item.module_key,
                step_key: item.step_key,
              })
            "
          >
            <span class="w-16 text-xs text-slate-400 shrink-0">
              {{ $t('ACADEMY.MINUTES', { n: item.minutes }) }}
            </span>
            <span class="min-w-0 text-slate-700 dark:text-slate-200">
              {{ item.title }}
              <span class="text-xs text-slate-400">
                · {{ kindLabel(item) }} · {{ item.module_title }}
              </span>
            </span>
          </button>
        </li>
      </ol>

      <!-- Para repasar -->
      <template v-if="goal.review && goal.review.length">
        <h3
          class="mt-4 mb-1 text-xs font-semibold uppercase text-slate-500 dark:text-slate-400"
        >
          {{ t('REVIEW') }}
        </h3>
        <div
          v-for="item in goal.review"
          :key="item.module_key"
          class="flex flex-wrap items-center justify-between gap-2 py-1 text-sm"
        >
          <span class="text-slate-700 dark:text-slate-200">
            {{ t('REVIEW_LINE', { title: item.title, n: item.days_ago }) }}
          </span>
          <woot-button
            v-if="item.quiz"
            size="small"
            variant="smooth"
            @click="$emit('quiz', item.quiz)"
          >
            {{ $t('ACADEMY.QUIZ') }}
          </woot-button>
        </div>
      </template>
    </div>
  </section>
</template>
