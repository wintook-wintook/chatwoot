<!--
  Lo que encontró el análisis de conversaciones (Cases::Ai::ConversationAnalyst): de qué hablan, quejas que se
  repiten, ventas que se escapan y clientes molestos. Cada #número abre su conversación.
-->
<script>
const T = 'CASE_TICKETS.BUSINESS_SUMMARY.ANALYSIS';

export default {
  name: 'AnalysisResult',
  props: {
    analysis: { type: Object, required: true },
    accountId: { type: Number, required: true },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    list(part) {
      return this.analysis[part] || [];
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
      v-if="!analysis.sample_size"
      class="m-0 text-sm text-slate-500 dark:text-slate-400"
    >
      {{ t('EMPTY') }}
    </p>
    <template v-else>
      <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
        {{ t('SAMPLE', { count: analysis.sample_size }) }}
      </p>
      <div class="grid gap-4 md:grid-cols-2">
        <section
          v-for="part in ['topics', 'complaints']"
          :key="part"
          class="flex flex-col gap-2 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-100 dark:border-slate-700"
          :data-test="`analysis-${part}`"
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
            <li v-for="g in list(part)" :key="g.label" class="py-1">
              <strong>{{ g.label }}</strong>
              <span v-if="g.count" class="text-slate-500 dark:text-slate-400">
                · {{ t('COUNT', { count: g.count }) }}
              </span>
              <button
                v-for="id in g.examples"
                :key="id"
                type="button"
                class="ml-1 text-xs text-woot-600 dark:text-woot-300 hover:underline"
                @click="openConversation(id)"
              >
                {{ `#${id}` }}
              </button>
            </li>
          </ul>
        </section>
        <section
          v-for="part in ['lost_sales', 'upset']"
          :key="part"
          class="flex flex-col gap-2 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-100 dark:border-slate-700"
          :data-test="`analysis-${part}`"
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
