<!--
  Comparar al equipo (Cases::Ai::TeamReview): una fila por persona con sus números, el semáforo por punto, su mayor
  fortaleza y lo que más debe mejorar; arriba, lo que se repite en todo el equipo. «Ver a detalle» corre el análisis
  de esa persona.
-->
<script>
import ReviewStats from './ReviewStats.vue';
import { LEVEL_CLASS } from './SellerReview.vue';

const T = 'CASE_TICKETS.BUSINESS_SUMMARY.ANALYSIS';

export default {
  name: 'TeamReview',
  components: { ReviewStats },
  props: {
    review: { type: Object, required: true },
    accountId: { type: Number, required: true },
  },
  emits: ['person'],
  LEVEL_CLASS,
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    openConversation(displayId) {
      this.$router.push({
        name: 'inbox_conversation',
        params: { accountId: this.accountId, conversation_id: displayId },
      });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-4">
    <p
      v-if="!(review.people || []).length"
      class="m-0 text-sm text-slate-500 dark:text-slate-400"
    >
      {{ t('EMPTY') }}
    </p>
    <template v-else>
      <section
        v-if="review.team"
        class="p-4 text-sm border rounded-lg bg-amber-50 border-amber-200 text-slate-800 dark:bg-slate-800 dark:border-slate-700 dark:text-slate-100"
      >
        <strong>{{ t('REVIEW.TEAM') }}</strong>
        {{ review.team }}
      </section>
      <section
        v-for="person in review.people"
        :key="person.user.id"
        class="flex flex-col gap-3 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-100 dark:border-slate-700"
        data-test="team-person"
      >
        <div class="flex items-center justify-between gap-2">
          <h3
            class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100"
          >
            {{ person.user.name }}
            <span class="font-normal text-slate-500">
              · {{ t('SAMPLE', { count: person.sample_size }) }}
            </span>
          </h3>
          <woot-button
            size="tiny"
            variant="smooth"
            color-scheme="secondary"
            @click="$emit('person', person.user.id)"
          >
            {{ t('REVIEW.DETAIL') }}
          </woot-button>
        </div>
        <ReviewStats :stats="person.stats || {}" compact />
        <div class="flex flex-wrap gap-x-4 gap-y-1 text-xs">
          <span
            v-for="score in person.scores"
            :key="score.key"
            class="flex items-center gap-1 text-slate-700 dark:text-slate-200"
            :title="score.why"
          >
            <span
              class="inline-block w-2.5 h-2.5 rounded-full"
              :class="$options.LEVEL_CLASS[score.level]"
            />
            {{ score.label }}
          </span>
        </div>
        <p
          v-if="person.strength"
          class="m-0 text-sm text-slate-700 dark:text-slate-200"
        >
          <strong>{{ t('REVIEW.STRENGTH') }}</strong>
          {{ person.strength }}
          <button
            v-if="person.strength_example"
            type="button"
            class="ml-1 text-xs text-woot-600 hover:underline"
            @click="openConversation(person.strength_example)"
          >
            {{ `#${person.strength_example}` }}
          </button>
        </p>
        <p
          v-if="person.improve"
          class="m-0 text-sm text-slate-700 dark:text-slate-200"
        >
          <strong>{{ t('REVIEW.TO_IMPROVE') }}</strong>
          {{ person.improve }}
          <button
            v-if="person.improve_example"
            type="button"
            class="ml-1 text-xs text-woot-600 hover:underline"
            @click="openConversation(person.improve_example)"
          >
            {{ `#${person.improve_example}` }}
          </button>
        </p>
      </section>
      <p class="m-0 text-[11px] text-slate-400 dark:text-slate-500">
        {{ t('DISCLAIMER') }}
      </p>
    </template>
  </div>
</template>
