<!--
  Academia Kontrolya — «Mi capacitación» (Inicio). Módulos de su rol, cada uno con
  lecciones (las guías de Dali) y ejercicios que el servidor revisa con los datos de verdad
  (Academy::Board / Academy::Checks): «Hazlo» lleva a la pantalla y empieza a contar,
  «Revisar» comprueba, «¿Cómo?» le pregunta a Dali. Los de contactos y casos se hacen sobre
  su Cliente de práctica. Los pasos de configuración («Configura tu cuenta», «Tu perfil») se
  revisan en vivo con cómo está la cuenta; los que traen valores de fábrica se aceptan con
  «Así me sirve» (confirm).
  2026-12-16: rutas (lo básico, tu área, los módulos de tu empresa, administrar), lecciones de 3–10 minutos (solo
  las secciones de la guía), minutos por paso y por módulo, objetivo diario con «Lo de hoy» y «Para repasar»
  (AcademyGoal) y «Ponme a prueba con Dali» al final de cada módulo.
  Dos pestañas (2026-12-04): «Bienvenida» (gracias, primeros pasos, cómo funciona y Dali: los
  módulos con tab welcome) y «Mi capacitación» (los demás). ?tab=welcome|training la elige.
  2026-12-16: tercera pestaña «Novedades» (?tab=news, AcademyNews): las lecciones con news: por versión.
-->
<script>
import AcademyAPI from 'dashboard/api/academy';
import MessageFormatter from 'shared/helpers/MessageFormatter';
import { toggleAssistant } from 'dashboard/helper/assistantState';
import { mapGetters } from 'vuex';
import AcademyGoal from 'dashboard/views/academy/AcademyGoal.vue';
import AcademyNews from 'dashboard/views/academy/AcademyNews.vue';
import { setNews } from 'dashboard/helper/academyNews';
import {
  HOW_CARDS,
  NEWS,
  TRAINING,
  WELCOME,
  defaultTab,
  groupStarts,
  modulesOf,
  nextModuleKey,
  percent,
  stepBlockedKey,
  stepTypeKey,
  usesPractice,
} from 'dashboard/views/academy/academyHelpers';

const T = 'ACADEMY';

export default {
  name: 'AcademyIndex',
  components: { AcademyGoal, AcademyNews },
  data() {
    return {
      board: null,
      isLoading: true,
      openKey: null,
      busy: null,
      notes: {}, // lo que contestó «Revisar», por paso
      guide: null,
      tab: null,
      howCards: HOW_CARDS,
      savingGoal: false,
    };
  },
  computed: {
    ...mapGetters({
      currentUser: 'getCurrentUser',
      getAccount: 'accounts/getAccount',
      currentRole: 'getCurrentRole',
    }),
    accountId() {
      return this.$route.params.accountId;
    },
    allModules() {
      return (this.board && this.board.modules) || [];
    },
    // Los módulos de la pestaña abierta.
    modules() {
      return modulesOf(this.allModules, this.tab || TRAINING);
    },
    hasWelcome() {
      return modulesOf(this.allModules, WELCOME).length > 0;
    },
    onWelcome() {
      return this.tab === WELCOME;
    },
    onNews() {
      return this.tab === NEWS;
    },
    news() {
      return (this.board && this.board.news) || {};
    },
    // Las pestañas: «Bienvenida» solo si tiene módulos de ahí; «Novedades» con cuántas no ha visto.
    tabs() {
      const list = [];
      if (this.hasWelcome)
        list.push({ key: WELCOME, label: this.t('TABS.WELCOME') });
      list.push({ key: TRAINING, label: this.t('TABS.TRAINING') });
      list.push({
        key: NEWS,
        label: this.t('TABS.NEWS'),
        count: this.news.pending || 0,
      });
      return list;
    },
    // Los primeros pasos de la cuenta (solo administradores): terminados → «¡Listo!».
    firstSteps() {
      return this.allModules.find(mod => mod.key === 'bienvenida') || null;
    },
    // Dali incluido (Kontrolya::AiTrial): días que le quedan con la llave de Kontrolya, o que ya terminaron.
    aiTrial() {
      const trial = (this.board && this.board.ai_trial) || {};
      if (!this.onWelcome || this.currentRole !== 'administrator') return null;
      return ['trial', 'ended'].includes(trial.source) ? trial : null;
    },
    // Plan-Constructor-CRM — la tarjeta «Arma tu Kontrolya con Dali» (solo el Administrador, como la pantalla).
    showBuilder() {
      return this.onWelcome && this.currentRole === 'administrator';
    },
    firstName() {
      const name = (this.currentUser && this.currentUser.name) || '';
      return name.split(' ')[0];
    },
    accountName() {
      const account = this.getAccount(Number(this.accountId)) || {};
      return account.name || '';
    },
    tabDone() {
      return this.modules.reduce((sum, mod) => sum + mod.done, 0);
    },
    tabTotal() {
      return this.modules.reduce((sum, mod) => sum + mod.total, 0);
    },
    practice() {
      return (this.board && this.board.practice) || {};
    },
    showPractice() {
      return !this.onWelcome && usesPractice(this.modules);
    },
    nextKey() {
      return nextModuleKey(this.modules);
    },
    totalPercent() {
      return percent(this.tabDone, this.tabTotal);
    },
    goal() {
      return (
        (!this.onWelcome && !this.onNews && this.board && this.board.goal) ||
        null
      );
    },
    // Novedades sin ver por paso: «modulo/paso» → new | changed (la etiqueta en la lista de la capacitación).
    unseenNews() {
      const map = {};
      (this.news.versions || []).forEach(version =>
        (version.items || []).forEach(item => {
          if (!item.seen) map[item.key] = item.kind;
        })
      );
      return map;
    },
    guideHtml() {
      return this.guide
        ? new MessageFormatter(this.guide.content).formattedMessage
        : '';
    },
  },
  watch: {
    // El megáfono o la versión del menú con Mi capacitación ya abierta: ?tab=news.
    '$route.query.tab'(tab) {
      if (tab === NEWS) this.showTab(NEWS);
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async load() {
      try {
        const { data } = await AcademyAPI.get();
        this.board = data;
        setNews(data.news);
        if (!this.tab)
          this.tab = defaultTab(data.modules, (this.$route.query || {}).tab);
        if (!this.openKey) this.openKey = this.nextKey;
      } finally {
        this.isLoading = false;
      }
    },
    showTab(tab, openKey = null) {
      this.tab = tab;
      this.openKey = openKey || this.nextKey;
      this.notes = {};
    },
    // Novedades: el módulo y el paso de una novedad (en el tablero).
    newsTarget(item) {
      const mod = this.allModules.find(m => m.key === item.module_key);
      const step = mod && mod.steps.find(s => s.key === item.step_key);
      return { mod, step };
    },
    // «Aprender»: la lección se abre aquí mismo; otro paso, en su pestaña y su módulo.
    learnNews(item) {
      const { mod, step } = this.newsTarget(item);
      if (!mod || !step) return;
      if (step.kind === 'lesson') {
        this.read(mod, step);
        return;
      }
      this.showTab(item.tab || TRAINING, mod.key);
      this.$nextTick(() => {
        const el = document.getElementById(`academy-module-${mod.key}`);
        if (el) el.scrollIntoView({ behavior: 'smooth', block: 'start' });
      });
    },
    // «Llévame»: la pantalla donde está; cuenta como vista.
    async goNews(item) {
      await this.seenNews(item);
      this.$router.push(`/app/accounts/${this.accountId}/${item.path}`);
    },
    async seenNews(item) {
      if (item.seen) return;
      await this.run(item.key, async () => {
        const { data } = await AcademyAPI.seen(item.module_key, item.step_key);
        setNews(data);
        this.board = { ...this.board, news: data };
      });
    },
    async seenAllNews() {
      await this.run('news/all', async () => {
        const { data } = await AcademyAPI.seenAll();
        setNews(data);
        this.board = { ...this.board, news: data };
      });
    },
    // «Ver más» de una tarjeta de «Cómo funciona»: la guía, sin contar como lección.
    async openGuide(key) {
      await this.run(`guide/${key}`, async () => {
        const { data } = await AcademyAPI.guide(key);
        this.guide = data;
      });
    },
    toggle(key) {
      this.openKey = this.openKey === key ? null : key;
    },
    percentOf(mod) {
      return percent(mod.done, mod.total);
    },
    blockedText(step) {
      const key = stepBlockedKey(step);
      return key ? this.t(key) : '';
    },
    typeLabel(step) {
      return this.t(stepTypeKey(step));
    },
    stepId(mod, step) {
      return `${mod.key}/${step.key}`;
    },
    async run(id, action) {
      this.busy = id;
      try {
        return await action();
      } catch (_e) {
        this.$emitter.emit('newToastMessage', { message: this.t('ERROR') });
        return null;
      } finally {
        this.busy = null;
      }
    },
    async read(mod, step) {
      await this.run(this.stepId(mod, step), async () => {
        const [{ data }] = await Promise.all([
          AcademyAPI.lesson(mod.key, step.key),
          AcademyAPI.start(mod.key, step.key),
        ]);
        this.guide = data;
        await this.load();
      });
    },
    async doIt(mod, step) {
      await this.run(this.stepId(mod, step), async () => {
        await AcademyAPI.start(mod.key, step.key);
        if (step.path) {
          this.$router.push(`/app/accounts/${this.accountId}/${step.path}`);
        } else {
          await this.load();
        }
      });
    },
    async check(mod, step) {
      const id = this.stepId(mod, step);
      await this.run(id, async () => {
        const { data } = await AcademyAPI.check(mod.key, step.key);
        this.notes = {
          ...this.notes,
          [id]: data.found ? this.t('FOUND') : data.message,
        };
        await this.load();
      });
    },
    groupStarts(index) {
      return groupStarts(this.modules, index);
    },
    async setGoal(minutes) {
      this.savingGoal = true;
      try {
        const { data } = await AcademyAPI.setGoal(minutes);
        this.board = data;
      } catch (_e) {
        this.$emitter.emit('newToastMessage', { message: this.t('ERROR') });
      } finally {
        this.savingGoal = false;
      }
    },
    // «Lo de hoy»: abre el módulo y, si es una lección, la lección.
    openFromPlan({ module_key: moduleKey, step_key: stepKey }) {
      this.openKey = moduleKey;
      const mod = this.modules.find(m => m.key === moduleKey);
      const step = mod && mod.steps.find(s => s.key === stepKey);
      if (step && step.kind === 'lesson') this.read(mod, step);
      this.$nextTick(() => {
        const el = document.getElementById(`academy-module-${moduleKey}`);
        if (el) el.scrollIntoView({ behavior: 'smooth', block: 'start' });
      });
    },
    // «Ver la guía completa» desde una lección.
    fullGuide() {
      if (this.guide) this.openGuide(this.guide.key);
    },
    askDali(question) {
      toggleAssistant(true);
      this.$nextTick(() => this.$emitter.emit('assistant:ask', question));
    },
    how(step) {
      this.askDali(
        this.t('HOW_QUESTION', { title: step.title, text: step.text || '' })
      );
    },
    async doSetup(mod, step) {
      if (step.path) {
        await this.doIt(mod, step);
        return;
      }
      await this.run(this.stepId(mod, step), () =>
        AcademyAPI.start(mod.key, step.key)
      );
      this.askDali(step.ask);
    },
    // «Hazlo con Dali»: el paso tiene pantalla y además Dali lo puede hacer.
    async withDali(mod, step) {
      await this.run(this.stepId(mod, step), () =>
        AcademyAPI.start(mod.key, step.key)
      );
      this.askDali(step.ask);
    },
    goTo(step) {
      this.$router.push(`/app/accounts/${this.accountId}/${step.path}`);
    },
    async confirm(mod, step, undo = false) {
      await this.run(this.stepId(mod, step), async () => {
        await AcademyAPI.confirm(mod.key, step.key, undo);
        await this.load();
      });
    },
    async createPractice(mod, step) {
      await this.run(this.stepId(mod, step), async () => {
        await AcademyAPI.createPractice();
        await AcademyAPI.check(mod.key, step.key);
        await this.load();
      });
    },
    openPractice() {
      this.$router.push(
        `/app/accounts/${this.accountId}/contacts/${this.practice.contact_id}`
      );
    },
    async deletePractice() {
      const ok = await this.$refs.confirmDelete.showConfirmation();
      if (!ok) return;
      await this.run('practice', async () => {
        const { data } = await AcademyAPI.deletePractice();
        this.board = data;
        this.$emitter.emit('newToastMessage', {
          message: this.t('PRACTICE.DELETED'),
        });
      });
    },
  },
};
</script>

<template>
  <div class="flex-1 overflow-y-auto bg-slate-25 dark:bg-slate-900">
    <div class="max-w-4xl px-4 py-6 mx-auto">
      <header class="mb-5">
        <h1
          class="m-0 text-2xl font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ t('TITLE') }}
        </h1>
        <!-- Pestañas: Bienvenida · Mi capacitación · Novedades -->
        <nav
          class="flex gap-4 mt-3 border-b border-slate-100 dark:border-slate-700"
        >
          <button
            v-for="item in tabs"
            :key="item.key"
            type="button"
            class="pb-2 -mb-px text-sm font-medium border-b-2"
            :class="
              tab === item.key
                ? 'border-woot-500 text-woot-600 dark:text-woot-300'
                : 'border-transparent text-slate-500 hover:text-slate-700 dark:text-slate-400'
            "
            @click="showTab(item.key)"
          >
            {{ item.label }}
            <span
              v-if="item.count"
              class="ml-1 px-1.5 text-xs rounded-full bg-woot-500 text-white"
            >
              {{ item.count }}
            </span>
          </button>
        </nav>
        <p
          v-if="onNews"
          class="mt-3 mb-3 text-sm text-slate-600 dark:text-slate-300"
        >
          {{ t('NEWS.SUBTITLE') }}
        </p>
        <p
          v-else-if="!onWelcome"
          class="mt-3 mb-3 text-sm text-slate-600 dark:text-slate-300"
        >
          {{ t('SUBTITLE') }}
        </p>
        <!-- Bienvenida: el gracias -->
        <div
          v-else
          class="p-4 mt-4 mb-3 border rounded-lg bg-woot-25 border-woot-100 dark:bg-woot-900/20 dark:border-woot-800"
        >
          <h2
            class="m-0 text-lg font-semibold text-slate-800 dark:text-slate-100"
          >
            {{ t('WELCOME.TITLE', { name: firstName }) }}
          </h2>
          <p class="mt-1 mb-0 text-sm text-slate-600 dark:text-slate-300">
            {{
              firstSteps
                ? t('WELCOME.INTRO', { account: accountName })
                : t('WELCOME.INTRO_MEMBER')
            }}
          </p>
        </div>
        <!-- Bienvenida: Dali incluido (la llave de OpenAI de Kontrolya los primeros días) -->
        <div
          v-if="aiTrial"
          class="flex flex-wrap items-center justify-between gap-3 p-3 mb-3 text-sm border rounded-lg"
          :class="
            aiTrial.source === 'trial'
              ? 'bg-green-50 border-green-100 text-green-800 dark:bg-green-900/20 dark:border-green-800 dark:text-green-200'
              : 'bg-amber-50 border-amber-100 text-amber-800 dark:bg-amber-900/20 dark:border-amber-800 dark:text-amber-200'
          "
        >
          <span>
            {{
              aiTrial.source === 'trial'
                ? t('WELCOME.AI_TRIAL', {
                    days: aiTrial.days_left,
                    date: aiTrial.until,
                  })
                : t('WELCOME.AI_TRIAL_ENDED')
            }}
          </span>
          <router-link
            :to="{
              name: 'settings_applications_integration',
              params: { accountId, integration_id: 'openai' },
            }"
            class="font-medium underline"
          >
            {{ t('WELCOME.AI_TRIAL_CONNECT') }}
          </router-link>
        </div>
        <!-- Bienvenida: arma tu Kontrolya platicando con Dali (Constructor de CRM) -->
        <div
          v-if="showBuilder"
          class="flex flex-wrap items-center justify-between gap-3 p-4 mb-3 border rounded-lg bg-white border-slate-100 dark:bg-slate-800 dark:border-slate-700"
        >
          <div class="min-w-0">
            <p
              class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100"
            >
              {{ t('WELCOME.BUILDER_TITLE') }}
            </p>
            <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
              {{ t('WELCOME.BUILDER_TEXT') }}
            </p>
          </div>
          <router-link
            :to="{ name: 'crm_builder', params: { accountId } }"
            class="px-3 py-2 text-sm font-medium text-white rounded-md bg-woot-500 hover:bg-woot-600"
          >
            {{ t('WELCOME.BUILDER_GO') }}
          </router-link>
        </div>
        <div
          v-if="board && tabTotal && !onNews"
          class="flex items-center gap-3"
        >
          <div
            class="flex-1 h-2 overflow-hidden rounded-full bg-slate-100 dark:bg-slate-800"
          >
            <div
              class="h-full rounded-full bg-woot-500"
              :style="{ width: `${totalPercent}%` }"
            />
          </div>
          <span class="text-sm text-slate-600 dark:text-slate-300">
            {{ t('PROGRESS', { done: tabDone, total: tabTotal }) }}
          </span>
        </div>
      </header>

      <p v-if="isLoading" class="text-sm text-slate-500">{{ t('LOADING') }}</p>
      <AcademyNews
        v-else-if="onNews"
        :news="news"
        :busy="busy"
        @learn="learnNews"
        @go="goNews"
        @seen="seenNews"
        @seenAll="seenAllNews"
      />
      <p
        v-else-if="!modules.length && !onWelcome"
        class="text-sm text-slate-500"
      >
        {{ t('EMPTY') }}
      </p>

      <template v-else>
        <AcademyGoal
          v-if="goal"
          :goal="goal"
          :busy="savingGoal"
          @set="setGoal"
          @open="openFromPlan"
          @quiz="askDali"
        />
        <!-- Cliente de práctica -->
        <section
          v-if="showPractice"
          class="flex flex-wrap items-center justify-between gap-3 p-4 mb-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
        >
          <div class="min-w-0">
            <h2
              class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100"
            >
              {{ t('PRACTICE.TITLE') }}
            </h2>
            <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
              {{ practice.contact_name || t('PRACTICE.NONE') }}
            </p>
          </div>
          <div v-if="practice.contact_id" class="flex gap-2">
            <woot-button size="small" variant="smooth" @click="openPractice">
              {{ t('PRACTICE.OPEN') }}
            </woot-button>
            <woot-button
              size="small"
              variant="clear"
              color-scheme="alert"
              :is-loading="busy === 'practice'"
              @click="deletePractice"
            >
              {{ t('PRACTICE.DELETE') }}
            </woot-button>
          </div>
        </section>

        <!-- Módulos, por ruta -->
        <template v-for="(mod, index) in modules">
          <h2
            v-if="!onWelcome && groupStarts(index)"
            :key="`group-${mod.key}`"
            class="mt-5 mb-2 text-xs font-semibold uppercase text-slate-500 dark:text-slate-400"
          >
            {{ t(`GROUPS.${mod.group || 'basics'}`) }}
          </h2>
          <section
            :id="`academy-module-${mod.key}`"
            :key="mod.key"
            class="mb-3 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
          >
            <button
              type="button"
              class="flex items-center w-full gap-3 px-4 py-3 text-left"
              @click="toggle(mod.key)"
            >
              <fluent-icon
                :icon="mod.status === 'done' ? 'checkmark-circle' : 'book'"
                size="20"
                :class="
                  mod.status === 'done' ? 'text-green-600' : 'text-slate-500'
                "
              />
              <span class="flex-1 min-w-0">
                <span
                  class="block font-medium text-slate-800 dark:text-slate-100"
                >
                  {{ mod.title }}
                  <span
                    v-if="mod.key === nextKey"
                    class="ml-2 px-2 py-0.5 text-xs rounded-full bg-woot-50 text-woot-700 dark:bg-woot-900/40 dark:text-woot-200"
                  >
                    {{ t('NEXT') }}
                  </span>
                </span>
                <span class="block text-sm text-slate-500 dark:text-slate-400">
                  {{ mod.summary }}
                </span>
              </span>
              <span
                class="text-sm text-right text-slate-600 dark:text-slate-300"
              >
                {{ t('MODULE_PROGRESS', { done: mod.done, total: mod.total }) }}
                <span v-if="mod.minutes" class="block text-xs text-slate-400">
                  {{
                    mod.status === 'in_progress' && mod.minutes_left
                      ? t('MODULE_LEFT', { n: mod.minutes_left })
                      : t('MODULE_TIME', { n: mod.minutes })
                  }}
                </span>
              </span>
              <span
                class="hidden w-20 h-1.5 overflow-hidden rounded-full sm:block bg-slate-100 dark:bg-slate-700"
              >
                <span
                  class="block h-full bg-woot-500"
                  :style="{ width: `${percentOf(mod)}%` }"
                />
              </span>
            </button>

            <ol
              v-if="openKey === mod.key"
              class="px-4 pb-4 m-0 list-none border-t border-slate-50 dark:border-slate-700"
            >
              <li
                v-for="step in mod.steps"
                :key="step.key"
                class="flex gap-3 py-3 border-b last:border-b-0 border-slate-50 dark:border-slate-700"
              >
                <fluent-icon
                  v-if="step.status === 'done'"
                  icon="checkmark-circle"
                  size="18"
                  class="mt-0.5 flex-shrink-0 text-green-600"
                />
                <!-- Pendiente: un círculo vacío (no hay ícono «circle» en el set) -->
                <span
                  v-else
                  class="mt-0.5 flex-shrink-0 w-[18px] h-[18px] rounded-full border-2 border-slate-300 dark:border-slate-600"
                />
                <div class="flex-1 min-w-0">
                  <p class="m-0 text-xs uppercase text-slate-400">
                    <span
                      v-if="unseenNews[stepId(mod, step)]"
                      class="px-1.5 py-0.5 mr-1 rounded normal-case bg-woot-50 text-woot-700 dark:bg-woot-900/40 dark:text-woot-200"
                    >
                      {{ t(`NEWS.KIND.${unseenNews[stepId(mod, step)]}`) }}
                    </span>
                    {{ typeLabel(step) }} · {{ t(`STATUS.${step.status}`) }}
                    <span v-if="step.minutes" class="normal-case">
                      · {{ t('MINUTES', { n: step.minutes }) }}
                    </span>
                  </p>
                  <p class="m-0 font-medium text-slate-800 dark:text-slate-100">
                    {{ step.title }}
                  </p>
                  <p
                    v-if="step.text"
                    class="m-0 mt-0.5 text-sm text-slate-600 dark:text-slate-300"
                  >
                    {{ step.text }}
                  </p>
                  <p
                    v-if="blockedText(step)"
                    class="m-0 mt-1 text-sm text-amber-700 dark:text-amber-300"
                  >
                    {{ blockedText(step) }}
                  </p>
                  <p
                    v-if="notes[stepId(mod, step)]"
                    class="m-0 mt-1 text-sm"
                    :class="
                      step.status === 'done'
                        ? 'text-green-700 dark:text-green-300'
                        : 'text-slate-700 dark:text-slate-200'
                    "
                  >
                    {{ notes[stepId(mod, step)] }}
                  </p>

                  <div class="flex flex-wrap gap-2 mt-2">
                    <woot-button
                      v-if="step.kind === 'lesson'"
                      size="small"
                      variant="smooth"
                      :is-loading="busy === stepId(mod, step)"
                      @click="read(mod, step)"
                    >
                      {{ step.status === 'done' ? t('READ_AGAIN') : t('READ') }}
                    </woot-button>
                    <!-- Configuración: ya está → «Ir» (y «Deshacer» si se aceptó a mano) -->
                    <template
                      v-else-if="
                        step.kind === 'setup' && step.status === 'done'
                      "
                    >
                      <span
                        v-if="step.confirmed_by"
                        class="self-center text-sm text-slate-500 dark:text-slate-400"
                      >
                        {{ t('CONFIRMED_BY', { name: step.confirmed_by }) }}
                      </span>
                      <woot-button
                        v-if="step.path"
                        size="small"
                        variant="clear"
                        @click="goTo(step)"
                      >
                        {{ t('GO') }}
                      </woot-button>
                      <woot-button
                        v-if="step.confirmed_by"
                        size="small"
                        variant="clear"
                        color-scheme="secondary"
                        :is-loading="busy === stepId(mod, step)"
                        @click="confirm(mod, step, true)"
                      >
                        {{ t('UNDO') }}
                      </woot-button>
                    </template>
                    <template v-else-if="step.kind === 'setup'">
                      <woot-button
                        size="small"
                        :is-loading="busy === stepId(mod, step)"
                        @click="doSetup(mod, step)"
                      >
                        {{ t('DO_IT') }}
                      </woot-button>
                      <woot-button
                        size="small"
                        variant="smooth"
                        :is-loading="busy === stepId(mod, step)"
                        @click="check(mod, step)"
                      >
                        {{ t('CHECK') }}
                      </woot-button>
                      <woot-button
                        v-if="step.ask && step.path"
                        size="small"
                        variant="smooth"
                        icon="chat"
                        @click="withDali(mod, step)"
                      >
                        {{ t('WITH_DALI') }}
                      </woot-button>
                      <woot-button
                        v-if="step.confirm"
                        size="small"
                        variant="smooth"
                        color-scheme="secondary"
                        :is-loading="busy === stepId(mod, step)"
                        @click="confirm(mod, step)"
                      >
                        {{ step.confirm }}
                      </woot-button>
                      <woot-button
                        size="small"
                        variant="clear"
                        color-scheme="secondary"
                        @click="how(step)"
                      >
                        {{ t('HOW') }}
                      </woot-button>
                    </template>
                    <template
                      v-else-if="step.status !== 'done' && !blockedText(step)"
                    >
                      <woot-button
                        v-if="step.key === 'practica' && !practice.contact_id"
                        size="small"
                        :is-loading="busy === stepId(mod, step)"
                        @click="createPractice(mod, step)"
                      >
                        {{ t('PRACTICE.CREATE') }}
                      </woot-button>
                      <template v-else>
                        <woot-button
                          v-if="step.path"
                          size="small"
                          :is-loading="busy === stepId(mod, step)"
                          @click="doIt(mod, step)"
                        >
                          {{ t('DO_IT') }}
                        </woot-button>
                        <woot-button
                          size="small"
                          variant="smooth"
                          :is-loading="busy === stepId(mod, step)"
                          @click="check(mod, step)"
                        >
                          {{ t('CHECK') }}
                        </woot-button>
                      </template>
                      <woot-button
                        size="small"
                        variant="clear"
                        color-scheme="secondary"
                        @click="how(step)"
                      >
                        {{ t('HOW') }}
                      </woot-button>
                    </template>
                  </div>
                </div>
              </li>
            </ol>
            <!-- Repaso: Dali le hace preguntas del módulo (práctica de recordar) -->
            <div
              v-if="openKey === mod.key && mod.quiz && mod.done"
              class="flex flex-wrap items-center gap-2 px-4 pb-4"
            >
              <woot-button
                size="small"
                variant="smooth"
                @click="askDali(mod.quiz)"
              >
                {{ t('QUIZ') }}
              </woot-button>
              <span class="text-xs text-slate-500 dark:text-slate-400">
                {{ t('QUIZ_HINT') }}
              </span>
            </div>
          </section>
        </template>

        <!-- Bienvenida: primeros pasos terminados -->
        <section
          v-if="onWelcome && firstSteps && firstSteps.status === 'done'"
          class="flex flex-wrap items-center justify-between gap-3 p-4 mb-3 border border-green-100 rounded-lg bg-green-50 dark:bg-green-900/20 dark:border-green-800"
        >
          <div class="min-w-0">
            <h2
              class="m-0 text-sm font-semibold text-green-800 dark:text-green-200"
            >
              {{ t('WELCOME.READY_TITLE') }}
            </h2>
            <p class="m-0 text-sm text-green-700 dark:text-green-300">
              {{ t('WELCOME.READY_TEXT') }}
            </p>
          </div>
          <woot-button size="small" @click="showTab('training', 'cuenta')">
            {{ t('WELCOME.READY_GO') }}
          </woot-button>
        </section>

        <!-- Bienvenida: cómo funciona Kontrolya -->
        <section v-if="onWelcome" class="mt-5">
          <h2
            class="m-0 mb-3 text-base font-semibold text-slate-800 dark:text-slate-100"
          >
            {{ t('WELCOME.HOW_TITLE') }}
          </h2>
          <div class="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
            <div
              v-for="card in howCards"
              :key="card.key"
              class="flex flex-col p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
            >
              <div class="flex items-center gap-2 mb-1">
                <fluent-icon
                  :icon="card.icon"
                  size="18"
                  class="text-woot-500"
                />
                <span class="font-medium text-slate-800 dark:text-slate-100">
                  {{ t(`WELCOME.CARDS.${card.key}.TITLE`) }}
                </span>
              </div>
              <p
                class="flex-1 mt-0 mb-2 text-sm text-slate-600 dark:text-slate-300"
              >
                {{ t(`WELCOME.CARDS.${card.key}.TEXT`) }}
              </p>
              <woot-button
                size="small"
                variant="link"
                class="self-start"
                :is-loading="busy === `guide/${card.guide}`"
                @click="openGuide(card.guide)"
              >
                {{ t('WELCOME.MORE') }}
              </woot-button>
            </div>
          </div>
          <p class="mt-3 text-sm text-slate-500 dark:text-slate-400">
            {{ t('WELCOME.MODULES_NOTE') }}
          </p>
        </section>
      </template>
    </div>

    <!-- La lección: el texto de la guía -->
    <woot-modal v-if="guide" :show="!!guide" :on-close="() => (guide = null)">
      <div class="flex flex-col h-auto overflow-auto max-h-[80vh] p-6">
        <h2
          class="m-0 mb-3 text-lg font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ guide.title }}
        </h2>
        <p
          v-if="guide.guide_title"
          class="m-0 mb-3 -mt-2 text-xs text-slate-500 dark:text-slate-400"
        >
          {{ guide.guide_title }}
          <template v-if="guide.minutes">
            · {{ t('MINUTES', { n: guide.minutes }) }}
          </template>
        </p>
        <!-- eslint-disable-next-line vue/no-v-html -->
        <div class="text-sm academy-guide" v-html="guideHtml" />
        <div class="flex justify-end gap-2 mt-4">
          <woot-button
            v-if="guide.guide_title"
            size="small"
            variant="clear"
            @click="fullGuide"
          >
            {{ t('FULL_GUIDE') }}
          </woot-button>
          <a
            v-if="guide.url"
            :href="guide.url"
            target="_blank"
            rel="noopener noreferrer"
            class="self-center text-sm underline text-woot-600"
          >
            {{ t('GUIDE.FULL') }}
          </a>
          <woot-button size="small" @click="guide = null">
            {{ t('GUIDE.CLOSE') }}
          </woot-button>
        </div>
      </div>
    </woot-modal>

    <woot-confirm-modal
      ref="confirmDelete"
      :title="t('PRACTICE.CONFIRM_TITLE')"
      :description="t('PRACTICE.CONFIRM_MESSAGE')"
      :confirm-label="t('PRACTICE.CONFIRM_YES')"
      :cancel-label="t('PRACTICE.CONFIRM_NO')"
    />
  </div>
</template>

<style scoped lang="scss">
.academy-guide :deep(h2) {
  @apply mt-4 mb-1 text-base font-semibold;
}
.academy-guide :deep(h3) {
  @apply mt-3 mb-1 text-sm font-semibold;
}
.academy-guide :deep(ol),
.academy-guide :deep(ul) {
  @apply pl-5 my-1;
}
</style>
