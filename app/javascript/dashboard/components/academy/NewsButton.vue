<!--
  Novedades de Kontrolya (2026-12-16) — el megáfono de la barra de arriba (AssistantTopBar). El globito dice cuántas
  novedades no ha visto (Academy::News: las de su rol y sus módulos); al darle clic lleva a Mi capacitación ›
  Novedades. Las importantes se abren solas en una ventanita una vez por sesión, hasta que las marque «Ya lo vi».
-->
<script>
import AcademyAPI from 'dashboard/api/academy';
import { newsState, refreshNews, setNews } from 'dashboard/helper/academyNews';

const SHOWN_KEY = 'kontrolya_news_shown';

export default {
  name: 'NewsButton',
  data() {
    return { state: newsState, showImportant: false, busy: null };
  },
  computed: {
    accountId() {
      return this.$route.params.accountId;
    },
    badge() {
      const n = this.state.pending;
      if (!n) return '';
      return n < 100 ? `${n}` : '99+';
    },
    important() {
      return this.state.important || [];
    },
  },
  watch: {
    accountId() {
      this.load();
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`ACADEMY.NEWS.${key}`, params);
    },
    async load() {
      if (!this.accountId) return;
      const data = await refreshNews();
      if (!data || !this.important.length) return;
      const shownKey = `${SHOWN_KEY}_${this.accountId}`;
      if (window.sessionStorage.getItem(shownKey)) return;
      window.sessionStorage.setItem(shownKey, '1');
      this.showImportant = true;
    },
    open() {
      this.showImportant = false;
      this.$router.push({
        name: 'academy',
        params: { accountId: this.accountId },
        query: { tab: 'news' },
      });
    },
    async seen(item) {
      this.busy = item.key;
      try {
        const { data } = await AcademyAPI.seen(item.module_key, item.step_key);
        setNews(data);
        if (!this.important.length) this.showImportant = false;
      } catch (_e) {
        this.$emitter.emit('newToastMessage', { message: this.t('ERROR') });
      } finally {
        this.busy = null;
      }
    },
  },
};
</script>

<template>
  <span class="relative inline-flex">
    <button
      v-tooltip.bottom="t('BUTTON')"
      type="button"
      class="relative flex items-center justify-center rounded-lg w-7 h-7 text-slate-600 hover:bg-slate-100 hover:text-slate-900 dark:text-slate-300 dark:hover:bg-slate-800 dark:hover:text-white"
      :aria-label="t('BUTTON')"
      @click="open"
    >
      <fluent-icon icon="megaphone" size="16" />
      <span
        v-if="badge"
        class="absolute -top-1 -right-1 min-w-[1rem] px-0.5 rounded-full text-xxs leading-4 text-center bg-woot-500 text-white"
      >
        {{ badge }}
      </span>
    </button>
    <woot-modal
      v-if="showImportant"
      :show="showImportant"
      :on-close="() => (showImportant = false)"
    >
      <div class="flex flex-col p-6 overflow-auto max-h-[80vh]">
        <h2
          class="m-0 mb-1 text-lg font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ t('IMPORTANT_TITLE') }}
        </h2>
        <p class="m-0 mb-4 text-sm text-slate-500 dark:text-slate-400">
          {{ t('VERSION', { version: state.version }) }}
        </p>
        <div
          v-for="item in important"
          :key="item.key"
          class="p-3 mb-2 border rounded-lg border-slate-100 dark:border-slate-700"
        >
          <p class="m-0 text-xs uppercase text-woot-600 dark:text-woot-300">
            {{ t(`KIND.${item.kind}`) }} · {{ item.module_title }}
          </p>
          <p class="m-0 font-medium text-slate-800 dark:text-slate-100">
            {{ item.title }}
          </p>
          <p class="m-0 mt-1 text-sm text-slate-600 dark:text-slate-300">
            {{ item.text }}
          </p>
          <woot-button
            class="mt-2"
            size="small"
            variant="smooth"
            :is-loading="busy === item.key"
            @click="seen(item)"
          >
            {{ t('SEEN') }}
          </woot-button>
        </div>
        <div class="flex justify-end gap-2 mt-3">
          <woot-button
            size="small"
            variant="clear"
            @click="showImportant = false"
          >
            {{ t('LATER') }}
          </woot-button>
          <woot-button size="small" @click="open">
            {{ t('SEE_ALL') }}
          </woot-button>
        </div>
      </div>
    </woot-modal>
  </span>
</template>
