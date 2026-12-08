<!--
  Análisis de conversaciones › «Sin atender ahora» (2026-12-08): las conversaciones abiertas donde el cliente escribió
  y nadie le contestó, agrupadas por cuánto lleva esperando (más de 1 día, más de 1 hora, más de 5 minutos, recién
  llegó). Cada una abre su conversación; «Nunca le han contestado» marca las que no han tenido ninguna respuesta.
  Al momento y sin IA (Reports::UnattendedList). Sigue a «Usuario»: equipo → todas; una persona → las suyas.
-->
<script>
import ConversationReviewsAPI from 'dashboard/api/conversationReviews';

const T = 'CASE_TICKETS.BUSINESS_SUMMARY.ANALYSIS.UNATTENDED';
const TONE = {
  day: 'text-red-700 dark:text-red-300',
  hour: 'text-amber-700 dark:text-amber-300',
  five: 'text-slate-700 dark:text-slate-200',
  new: 'text-slate-500 dark:text-slate-400',
};

// «3 min», «5 h», «2 d»: cuánto lleva esperando.
export const waitedText = (from, now = Date.now()) => {
  const minutes = Math.max(0, Math.floor((now - new Date(from)) / 60000));
  if (minutes < 60) return `${minutes} min`;
  const hours = Math.floor(minutes / 60);
  if (hours < 24) return `${hours} h`;
  return `${Math.floor(hours / 24)} d`;
};

export default {
  name: 'UnattendedNow',
  props: {
    accountId: { type: Number, required: true },
    // team / compare / el id de una persona (como «Usuario» del análisis).
    who: { type: String, default: 'team' },
  },
  data() {
    return { data: null, loading: false, open: { new: false } };
  },
  computed: {
    userId() {
      return /^\d+$/.test(this.who) ? Number(this.who) : null;
    },
    groups() {
      return (this.data && this.data.groups) || [];
    },
  },
  watch: {
    who: 'load',
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    tone(key) {
      return TONE[key];
    },
    waited(item) {
      return waitedText(item.waiting_from);
    },
    isOpen(key) {
      return this.open[key] !== false;
    },
    toggle(key) {
      this.open = { ...this.open, [key]: !this.isOpen(key) };
    },
    async load() {
      this.loading = true;
      try {
        const { data } = await ConversationReviewsAPI.unattended(
          this.userId ? { user_id: this.userId } : {}
        );
        this.data = data;
      } catch {
        this.data = null;
      } finally {
        this.loading = false;
      }
    },
    conversationRoute(id) {
      return {
        name: 'inbox_conversation',
        params: { accountId: this.accountId, conversation_id: id },
      };
    },
    seeAll() {
      return {
        name: 'conversation_unattended',
        params: { accountId: this.accountId },
        query: { assignee: 'all', status: 'open' },
      };
    },
  },
};
</script>

<template>
  <section
    class="flex flex-col gap-3 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-100 dark:border-slate-700"
    data-test="analysis-unattended"
  >
    <div class="flex flex-wrap items-center justify-between gap-2">
      <div>
        <h3
          class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ t('TITLE') }}
          <span
            v-if="data"
            class="ml-1 font-normal text-slate-500 dark:text-slate-400"
          >
            · {{ t('TOTAL', { count: data.total }) }}
            <template v-if="data.never">
              · {{ t('NEVER_TOTAL', { count: data.never }) }}
            </template>
          </span>
        </h3>
        <p class="m-0 mt-0.5 text-xs text-slate-500 dark:text-slate-400">
          {{ t('HINT') }}
        </p>
      </div>
      <div class="flex items-center gap-2">
        <router-link
          v-if="data && data.total && !userId"
          :to="seeAll()"
          class="text-xs text-woot-600 dark:text-woot-300 hover:underline"
        >
          {{ t('SEE_ALL') }}
        </router-link>
        <woot-button
          size="tiny"
          variant="clear"
          color-scheme="secondary"
          icon="arrow-clockwise"
          :is-loading="loading"
          data-test="analysis-unattended-reload"
          @click="load"
        >
          {{ t('RELOAD') }}
        </woot-button>
      </div>
    </div>
    <p
      v-if="data && !data.total"
      class="m-0 text-sm text-green-700 dark:text-green-300"
    >
      {{ t('NONE') }}
    </p>
    <div v-else-if="data" class="grid gap-3 md:grid-cols-2">
      <div
        v-for="group in groups"
        :key="group.key"
        class="flex flex-col gap-1"
        :data-test="`analysis-unattended-${group.key}`"
      >
        <button
          type="button"
          class="flex items-center gap-1 p-0 text-sm font-semibold text-left"
          :class="tone(group.key)"
          @click="toggle(group.key)"
        >
          <fluent-icon
            :icon="isOpen(group.key) ? 'chevron-down' : 'chevron-right'"
            size="12"
          />
          {{ t(`GROUPS.${group.key}`) }} · {{ group.count }}
        </button>
        <p
          v-if="isOpen(group.key) && !group.count"
          class="m-0 text-xs text-slate-400"
        >
          —
        </p>
        <ul
          v-else-if="isOpen(group.key)"
          class="p-0 m-0 text-sm list-none text-slate-700 dark:text-slate-200"
        >
          <li
            v-for="item in group.items"
            :key="item.id"
            class="flex flex-wrap items-baseline gap-x-1.5 py-0.5"
          >
            <router-link
              :to="conversationRoute(item.id)"
              class="font-mono text-xs font-semibold text-woot-600 dark:text-woot-300 hover:underline"
            >
              {{ `#${item.id}` }}
            </router-link>
            <span class="font-medium">{{ item.contact || '—' }}</span>
            <span class="text-xs text-slate-500 dark:text-slate-400">
              · {{ item.inbox }} · {{ item.assignee || t('NO_ASSIGNEE') }} ·
              {{ t('WAITING', { time: waited(item) }) }}
            </span>
            <span
              v-if="item.level"
              class="px-1.5 text-[11px] rounded bg-amber-50 text-amber-700 dark:bg-amber-900/30 dark:text-amber-300"
            >
              {{ t(item.level >= 2 ? 'ESCALATED' : 'WARNED') }}
            </span>
            <span
              v-if="item.never"
              class="px-1.5 text-[11px] rounded bg-red-50 text-red-700 dark:bg-red-900/30 dark:text-red-300"
            >
              {{ t('NEVER') }}
            </span>
          </li>
          <li
            v-if="group.count > group.items.length"
            class="text-xs text-slate-500"
          >
            {{ t('MORE', { count: group.count - group.items.length }) }}
          </li>
        </ul>
      </div>
    </div>
  </section>
</template>
