<!--
  Plan-Constructor-CRM — «Construye tu Kontrolya con Dali» (solo el Administrador). Izquierda, la plática: Dali pregunta
  como consultor y va armando el plano. Derecha, «Así va quedando tu Kontrolya»: el plano por secciones (Nuevo / Ya lo
  tienes), lo que haría «Construir», el botón Construir y «Deshacer la última construcción». Dali nunca construye: lo
  hace el Administrador con el botón. Ruta: constructor (Inicio, debajo de Mi capacitación).
  2026-12-07: es «Dali · Constructor». Si Dali, el asistente, le pasa algo de construir, llega en ?pedir= y se manda solo;
  lo que no es de construir (message.ask) se le pasa al asistente: se abre su panel con la pregunta. Al construir, los
  bloques se van marcando uno por uno (BuildProgress).
  2026-12-11: dos pestañas: «Tu Kontrolya» (lo de siempre) y «Tableros» (Tablero de control, BoardsBuilder; ?tab=tableros,
  con el módulo prendido). El ?pedir= de la pestaña Tableros lo toma BoardsBuilder.
-->
<script>
import { useAlert } from 'dashboard/composables';
import CrmBuilderAPI from 'dashboard/api/crmBuilder';
import { toggleAssistant } from 'dashboard/helper/assistantState';
import PlanPanel from './PlanPanel.vue';
import BuildProgress from './BuildProgress.vue';
import BoardsBuilder from './BoardsBuilder.vue';

export default {
  name: 'CrmBuilder',
  components: { PlanPanel, BuildProgress, BoardsBuilder },
  data() {
    return {
      state: null,
      draft: '',
      sending: false,
      building: false,
      lastResult: null,
      progress: null,
      // La pregunta antes de Construir / Deshacer / Empezar de nuevo (ventana de Kontrolya, no la del navegador).
      confirm: { title: '', description: '', yes: '' },
    };
  },
  computed: {
    name() {
      return this.state?.assistant_name || 'Dali';
    },
    messages() {
      return this.state?.messages || [];
    },
    starters() {
      return ['S1', 'S2', 'S3'].map(k => this.t(`STARTERS.${k}`));
    },
    tab() {
      return this.$route.query.tab === 'tableros' && this.boardsOn
        ? 'tableros'
        : 'crm';
    },
    // Tablero de control: es un módulo (el servidor lo vuelve a revisar).
    boardsOn() {
      const has = this.$store.getters['accounts/hasCapability'];
      const accountId = Number(this.$route.params.accountId);
      return has ? has(accountId, 'control_board') : true;
    },
  },
  watch: {
    // Dali, el asistente, abrió el Constructor con un pedido estando ya aquí.
    '$route.query.pedir'(text) {
      if (text && this.state && this.tab === 'crm') this.takeRequest();
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`CRM_BUILDER.${key}`, params);
    },
    async load() {
      const { data } = await CrmBuilderAPI.show();
      this.state = data;
      this.scroll();
      this.takeRequest();
    },
    // El pedido que mandó Dali, el asistente (?pedir=): se manda solo y se quita de la dirección.
    takeRequest() {
      const text = this.$route.query.pedir;
      if (!text || this.tab !== 'crm') return;
      this.$router.replace({ query: {} });
      if (this.state.available) this.send(String(text));
      else this.draft = String(text);
    },
    // Lo que no es de construir: se abre Dali, el asistente, con la pregunta ya escrita.
    askAssistant(question) {
      toggleAssistant(true);
      setTimeout(() => this.$emitter.emit('assistant:ask', question), 400);
    },
    async send(text) {
      const content = (text || this.draft).trim();
      if (!content || this.sending) return;
      this.sending = true;
      this.draft = '';
      this.state.messages = [
        ...this.messages,
        { role: 'user', content, at: new Date().toISOString() },
      ];
      this.scroll();
      try {
        const { data } = await CrmBuilderAPI.send(content);
        this.state = data;
        const last = data.messages[data.messages.length - 1];
        if (last && last.ask) this.askAssistant(last.ask);
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('ERROR'));
      } finally {
        this.sending = false;
        this.scroll();
      }
    },
    async savePlan(plan) {
      try {
        const { data } = await CrmBuilderAPI.savePlan(plan);
        this.state = data;
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('ERROR'));
      }
    },
    async build() {
      if (!(await this.askConfirm('BUILD', { n: this.state.changes.length })))
        return;
      this.building = true;
      try {
        const { data } = await CrmBuilderAPI.build();
        this.state = data;
        this.lastResult = { kind: 'built', ...data.built };
        this.progress = data.built;
        this.$store.dispatch('accounts/get');
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('ERROR'));
      } finally {
        this.building = false;
      }
    },
    async undo() {
      if (!(await this.askConfirm('UNDO'))) return;
      this.building = true;
      try {
        const { data } = await CrmBuilderAPI.undo();
        this.state = data;
        this.lastResult = {
          kind: 'undone',
          done: data.undone.undone,
          skipped: data.undone.kept,
        };
        useAlert(this.t('UNDONE'));
        this.$store.dispatch('accounts/get');
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('ERROR'));
      } finally {
        this.building = false;
      }
    },
    async reset() {
      if (!(await this.askConfirm('RESET'))) return;
      const { data } = await CrmBuilderAPI.reset();
      this.state = data;
      this.lastResult = null;
    },
    // 2026-12-08: antes era window.confirm (el aviso del navegador); ahora la ventana de confirmar de Kontrolya.
    askConfirm(kind, params = {}) {
      this.confirm = {
        title: this.t(`${kind}_TITLE`),
        description: this.t(`${kind}_CONFIRM`, params),
        yes: this.t(`${kind}_YES`),
      };
      return this.$refs.confirmModal.showConfirmation();
    },
    setTab(tab) {
      this.$router
        .replace({ query: tab === 'tableros' ? { tab } : {} })
        .catch(() => {});
    },
    scroll() {
      this.$nextTick(() => {
        const box = this.$refs.chat;
        if (box) box.scrollTop = box.scrollHeight;
      });
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 w-full h-full overflow-hidden bg-slate-25 dark:bg-slate-900"
  >
    <header
      class="flex flex-wrap items-start justify-between gap-3 px-6 pt-5 pb-3"
    >
      <div class="min-w-0">
        <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
          {{ t('TITLE', { name }) }}
        </h1>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{ t('SUBTITLE', { name }) }}
        </p>
      </div>
      <!-- «Empezar de nuevo»: lo que lleva no le gustó; la plática se guarda y el plano vuelve a como está su cuenta -->
      <woot-button
        v-if="state && tab === 'crm'"
        variant="smooth"
        color-scheme="secondary"
        icon="arrow-rotate-counter-clockwise"
        :title="t('RESET_HINT')"
        @click="reset"
      >
        {{ t('RESET') }}
      </woot-button>
    </header>

    <!-- Pestañas: Tu Kontrolya | Tableros (Tablero de control) -->
    <nav v-if="boardsOn" class="flex gap-1 px-6 pb-3">
      <button
        v-for="key in ['crm', 'tableros']"
        :key="key"
        type="button"
        class="px-3 py-1 text-sm rounded-full border"
        :class="
          tab === key
            ? 'border-woot-500 bg-woot-50 text-woot-700'
            : 'border-slate-200 text-slate-600 bg-white dark:bg-slate-800 dark:text-slate-200'
        "
        @click="setTab(key)"
      >
        {{ t(`TABS.${key}`) }}
      </button>
    </nav>

    <BoardsBuilder v-if="tab === 'tableros'" />

    <div
      v-if="state && tab === 'crm'"
      class="grid flex-1 min-h-0 gap-4 px-6 pb-6 lg:grid-cols-[minmax(0,1fr)_minmax(0,1fr)]"
    >
      <!-- La plática con Dali · Constructor -->
      <section
        class="flex flex-col min-h-0 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      >
        <div
          class="flex items-center gap-2 px-4 py-2 text-sm font-medium border-b border-slate-100 text-woot-700 dark:border-slate-700 dark:text-woot-300"
        >
          <fluent-icon icon="wand" size="16" />
          {{ t('BUILDER_NAME', { name }) }}
        </div>
        <div ref="chat" class="flex flex-col flex-1 gap-3 p-4 overflow-y-auto">
          <p
            v-if="!state.available"
            class="p-2 m-0 text-sm rounded bg-amber-50 text-amber-800"
          >
            {{ t('NO_AI', { name }) }}
          </p>
          <div
            v-for="(message, i) in messages"
            :key="i"
            class="max-w-[85%] px-3 py-2 text-sm rounded-lg whitespace-pre-line"
            :class="
              message.role === 'user'
                ? 'self-end bg-woot-500 text-white'
                : 'self-start bg-slate-50 dark:bg-slate-700 text-slate-800 dark:text-slate-100'
            "
          >
            {{ message.content }}
            <button
              v-if="message.ask"
              type="button"
              class="flex items-center gap-1 mt-2 text-xs font-medium text-woot-600 hover:underline dark:text-woot-300"
              @click="askAssistant(message.ask)"
            >
              <fluent-icon icon="chat-multiple" size="12" />
              {{ t('ASK_ASSISTANT', { name }) }}
            </button>
          </div>
          <p v-if="sending" class="m-0 text-xs text-slate-500">
            {{ t('THINKING', { name }) }}
          </p>
          <div
            v-if="!messages.length && state.available"
            class="flex flex-wrap gap-2"
          >
            <button
              v-for="starter in starters"
              :key="starter"
              type="button"
              class="px-3 py-1 text-sm border rounded-full border-woot-200 text-woot-700 hover:bg-woot-50"
              @click="send(starter)"
            >
              {{ starter }}
            </button>
          </div>
        </div>
        <form
          class="flex gap-2 p-3 border-t border-slate-100 dark:border-slate-700"
          @submit.prevent="send()"
        >
          <textarea
            v-model="draft"
            rows="2"
            class="flex-1 !mb-0 resize-none"
            :placeholder="t('PLACEHOLDER', { name })"
            :disabled="!state.available"
            @keydown.enter.exact.prevent="send()"
          />
          <woot-button
            :is-loading="sending"
            :disabled="!draft.trim() || !state.available"
            @click="send()"
          >
            {{ t('SEND') }}
          </woot-button>
        </form>
      </section>

      <!-- Así va quedando -->
      <PlanPanel
        :state="state"
        :name="name"
        :building="building"
        :last-result="lastResult"
        @save="savePlan"
        @build="build"
        @undo="undo"
      />
    </div>

    <!-- Construyendo: los bloques se van marcando -->
    <BuildProgress
      v-if="progress"
      :result="progress"
      :name="name"
      @close="progress = null"
    />

    <woot-confirm-modal
      ref="confirmModal"
      :title="confirm.title"
      :description="confirm.description"
      :confirm-label="confirm.yes"
      :cancel-label="t('CONFIRM_NO')"
    />
  </div>
</template>
