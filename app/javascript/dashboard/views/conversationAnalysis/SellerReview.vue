<!--
  Análisis de una persona (Cases::Ai::SellerReview): sus números, el semáforo por punto del enfoque, lo que hace
  bien, lo que debe mejorar con «lo que pudo decir», sus ventas que se escapan y clientes molestos. Cada #número
  abre su conversación.
-->
<script>
import ReviewStats from './ReviewStats.vue';

const T = 'CASE_TICKETS.BUSINESS_SUMMARY.ANALYSIS';
export const LEVEL_CLASS = {
  green: 'bg-green-500',
  yellow: 'bg-amber-400',
  red: 'bg-red-500',
  none: 'bg-slate-300 dark:bg-slate-500',
};

export default {
  name: 'SellerReview',
  components: { ReviewStats },
  props: {
    review: { type: Object, required: true },
    accountId: { type: Number, required: true },
  },
  LEVEL_CLASS,
  computed: {
    name() {
      return (this.review.user && this.review.user.name) || '';
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    list(part) {
      return this.review[part] || [];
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
    <section
      class="flex flex-col gap-3 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-100 dark:border-slate-700"
    >
      <h3
        class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
      >
        {{ t('REVIEW.TITLE', { name }) }}
      </h3>
      <ReviewStats :stats="review.stats || {}" />
      <p
        v-if="review.summary"
        class="m-0 text-sm text-slate-700 dark:text-slate-200"
      >
        {{ review.summary }}
      </p>
      <p
        v-if="!review.sample_size"
        class="m-0 text-sm text-slate-500 dark:text-slate-400"
      >
        {{ t('REVIEW.EMPTY') }}
      </p>
      <p v-else class="m-0 text-xs text-slate-500 dark:text-slate-400">
        {{ t('SAMPLE', { count: review.sample_size }) }}
      </p>
    </section>

    <template v-if="review.sample_size">
      <section
        class="flex flex-col gap-2 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-100 dark:border-slate-700"
        data-test="review-scores"
      >
        <h3
          class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ t('REVIEW.SCORES') }}
        </h3>
        <ul
          class="p-0 m-0 text-sm list-none text-slate-700 dark:text-slate-200"
        >
          <li
            v-for="score in list('scores')"
            :key="score.key"
            class="flex items-start gap-2 py-1.5"
          >
            <span
              class="inline-block w-3 h-3 mt-1 rounded-full shrink-0"
              :class="$options.LEVEL_CLASS[score.level]"
              :title="t(`REVIEW.LEVELS.${score.level}`)"
            />
            <span>
              <strong>{{ score.label }}</strong>
              — {{ score.why || t('REVIEW.NO_DATA') }}
              <button
                v-if="score.example"
                type="button"
                class="ml-1 text-xs text-woot-600 dark:text-woot-300 hover:underline"
                @click="openConversation(score.example)"
              >
                {{ `#${score.example}` }}
              </button>
            </span>
          </li>
        </ul>
      </section>

      <div class="grid gap-4 md:grid-cols-2">
        <section
          v-for="part in ['strengths', 'improve']"
          :key="part"
          class="flex flex-col gap-2 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-100 dark:border-slate-700"
          :data-test="`review-${part}`"
        >
          <h3
            class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100"
          >
            {{ t(`REVIEW.${part.toUpperCase()}`) }}
          </h3>
          <p v-if="!list(part).length" class="m-0 text-sm text-slate-400">—</p>
          <ul
            v-else
            class="p-0 m-0 text-sm list-none text-slate-700 dark:text-slate-200"
          >
            <li v-for="(item, i) in list(part)" :key="i" class="py-1">
              {{ item.text }}
              <button
                v-if="item.example"
                type="button"
                class="ml-1 text-xs text-woot-600 dark:text-woot-300 hover:underline"
                @click="openConversation(item.example)"
              >
                {{ `#${item.example}` }}
              </button>
              <p
                v-if="item.better"
                class="px-2 py-1 m-0 mt-1 text-xs italic rounded bg-green-50 text-green-800 dark:bg-slate-700 dark:text-green-300"
              >
                {{ t('REVIEW.BETTER', { text: item.better }) }}
              </p>
            </li>
          </ul>
        </section>
        <section
          v-for="part in ['lost_sales', 'upset']"
          :key="part"
          class="flex flex-col gap-2 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-100 dark:border-slate-700"
        >
          <h3
            class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100"
          >
            {{ t(part) }}
          </h3>
          <p v-if="!list(part).length" class="m-0 text-sm text-slate-400">—</p>
          <ul
            v-else
            class="p-0 m-0 text-sm list-none text-slate-700 dark:text-slate-200"
          >
            <li
              v-for="item in list(part)"
              :key="item.conversation"
              class="py-1"
            >
              <button
                type="button"
                class="font-mono text-xs font-semibold text-woot-600 dark:text-woot-300 hover:underline"
                @click="openConversation(item.conversation)"
              >
                {{ `#${item.conversation}` }}
              </button>
              {{ item.why }}
            </li>
          </ul>
        </section>
      </div>
      <p class="m-0 text-[11px] text-slate-400 dark:text-slate-500">
        {{ t('DISCLAIMER') }}
      </p>
    </template>
  </div>
</template>
