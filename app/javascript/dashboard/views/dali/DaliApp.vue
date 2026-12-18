<!--
  Portal de Dali — Dali a pantalla completa, pensado para el teléfono y para
  instalarse como app («Agregar a pantalla de inicio»; manifiesto /dali-manifest.json).
    /dali  y  /app/dali          → el de la empresa activa
    /app/accounts/:id/dali       → el de esa empresa
  Misma sesión, permisos y plática que el panel de la plataforma (AssistantChat), más:
  dictado, botones rápidos (Assistant::Capabilities.shortcuts) y cambio de empresa.
  Lo que Dali abre (una cotización, un caso) se abre en la plataforma; de ahí
  «Volver a Dali» (Dashboard.vue) regresa al portal.
-->
<script>
import { mapGetters } from 'vuex';
import {
  assistantState,
  DEFAULT_ASSISTANT_NAME,
} from 'dashboard/helper/assistantState';
import AssistantChat from 'dashboard/components/assistant/AssistantChat.vue';
import DaliNotifications from './DaliNotifications.vue'; // campanita, franja y avisos push
import AppVersionBanner from 'dashboard/components/app/AppVersionBanner.vue'; // «Hay una versión nueva»
import { reloadApp } from 'dashboard/helper/appVersion';
import { daliPushState } from 'dashboard/helper/daliPush';
import { markDaliReturn } from 'dashboard/helper/daliPortal';
import { frontendURL } from 'dashboard/helper/URLHelper';

const T = 'ASSISTANT.PORTAL';

export default {
  name: 'DaliApp',
  components: { AssistantChat, DaliNotifications, AppVersionBanner },
  data() {
    return {
      state: assistantState,
      shortcuts: [],
      menuOpen: false,
      installPrompt: null,
    };
  },
  computed: {
    ...mapGetters({ currentUser: 'getCurrentUser' }),
    name() {
      return this.state.name || DEFAULT_ASSISTANT_NAME;
    },
    accountId() {
      return Number(this.$route.params.accountId);
    },
    accounts() {
      return (this.currentUser && this.currentUser.accounts) || [];
    },
    // Quien ve la Agenda tiene «Mis visitas» (Assistant::Capabilities.shortcuts 'route'): lo de los técnicos.
    hasRoute() {
      return this.shortcuts.some(s => s.key === 'route');
    },
    // Con Venta en ruta, «Ruta de hoy» del vendedor (shortcut 'route_sales'): sus clientes del día.
    salesRoute() {
      return this.shortcuts.find(s => s.key === 'route_sales');
    },
    accountName() {
      const account = this.accounts.find(a => a.id === this.accountId);
      return account ? account.name : '';
    },
  },
  watch: {
    // Desde un aviso push con Dali ya abierto (el service worker navega la ventana).
    '$route.query.conversation'(id) {
      if (id && this.chatLoaded) this.openFromNotice(id);
    },
  },
  mounted() {
    document.title = this.appTitle();
    window.addEventListener('beforeinstallprompt', this.onInstallPrompt);
  },
  beforeDestroy() {
    window.removeEventListener('beforeinstallprompt', this.onInstallPrompt);
  },
  methods: {
    // Título de la app sin «Dali» (2026-11-30): el nombre de la empresa o Kontrolya.
    appTitle() {
      return this.accountName || 'Kontrolya';
    },
    t(key, params) {
      return this.$t(`${T}.${key}`, { name: this.name, ...params });
    },
    onLoaded(data) {
      this.shortcuts = data.shortcuts || [];
      document.title = this.appTitle();
      this.chatLoaded = true;
      const { conversation } = this.$route.query;
      if (conversation) this.openFromNotice(conversation);
    },
    // Tocó un aviso push: Dali le lee esa conversación y el aviso queda leído.
    openFromNotice(displayId) {
      this.$router.replace({ query: {} });
      this.$refs.notices?.openConversation(displayId);
      this.ask(
        this.$t('ASSISTANT.PORTAL.NOTICES.ASK_CONVERSATION', { id: displayId })
      );
    },
    ask(text) {
      this.$refs.chat.ask(text);
    },
    pushOff() {
      return ['off'].includes(daliPushState());
    },
    enablePush() {
      this.menuOpen = false;
      this.$refs.notices.enablePush();
    },
    // Chrome/Android ofrece instalar; en iPhone es «Compartir › Agregar a inicio».
    onInstallPrompt(event) {
      event.preventDefault();
      this.installPrompt = event;
    },
    async install() {
      this.menuOpen = false;
      if (!this.installPrompt) return;
      this.installPrompt.prompt();
      await this.installPrompt.userChoice;
      this.installPrompt = null;
    },
    reload() {
      this.menuOpen = false;
      reloadApp();
    },
    reset() {
      this.menuOpen = false;
      this.$refs.chat.reset();
    },
    switchAccount(id) {
      this.menuOpen = false;
      if (id === this.accountId) return;
      // Recarga completa: la plataforma activa la empresa al abrirla (App.vue).
      window.location.assign(frontendURL(`accounts/${id}/dali`));
    },
    openRoute() {
      this.openPlatform(frontendURL(`accounts/${this.accountId}/campo`));
    },
    openPlatform(path) {
      this.menuOpen = false;
      if (path && /^https?:\/\//.test(path)) {
        window.open(path, '_blank', 'noopener');
        return;
      }
      markDaliReturn(this.$route.fullPath);
      this.$router.push(
        path || frontendURL(`accounts/${this.accountId}/start`)
      );
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col w-full bg-white h-[100dvh] dark:bg-slate-900 text-slate-800 dark:text-slate-100"
  >
    <header
      class="relative flex items-center gap-3 px-4 py-3 border-b border-slate-100 dark:border-slate-800"
    >
      <!-- Sin la palabra «Dali» (2026-11-30): el logo de Kontrolya, el mismo de la barra de arriba. -->
      <img
        src="/brand-assets/kontrolya/logo.png"
        alt="Kontrolya"
        class="object-contain w-auto h-8 max-w-[9rem] shrink-0 select-none"
        draggable="false"
        data-test="dali-logo"
      />
      <div class="flex flex-col flex-1 min-w-0">
        <span class="text-sm font-medium truncate">{{ accountName }}</span>
      </div>
      <!-- Venta en ruta: le pregunta a Dali por los clientes del día del vendedor -->
      <woot-button
        v-if="salesRoute"
        size="small"
        variant="smooth"
        icon="location"
        @click="ask(salesRoute.prompt)"
      >
        {{ salesRoute.label }}
      </woot-button>
      <!-- Portal de campo (Mis visitas): llegar, fotos, firma; regresa con «Volver a Dali» -->
      <woot-button
        v-if="hasRoute"
        size="small"
        variant="smooth"
        color-scheme="secondary"
        icon="map"
        @click="openRoute"
      >
        {{ t('MY_ROUTE') }}
      </woot-button>
      <DaliNotifications ref="notices" @ask="ask" />
      <woot-button
        :aria-label="t('NEW')"
        size="small"
        variant="clear"
        color-scheme="secondary"
        icon="add"
        @click="reset"
      />
      <woot-button
        :aria-label="t('MENU')"
        size="small"
        variant="clear"
        color-scheme="secondary"
        icon="more-vertical"
        @click="menuOpen = !menuOpen"
      />
      <div
        v-if="menuOpen"
        class="absolute z-10 w-64 py-1 bg-white border rounded-lg shadow-lg right-3 top-14 border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      >
        <button type="button" class="dali-menu-item" @click="openPlatform()">
          {{ t('OPEN_PLATFORM') }}
        </button>
        <button
          type="button"
          class="dali-menu-item"
          data-test="dali-reload"
          @click="reload"
        >
          {{ $t('APP_UPDATE.MENU') }}
        </button>
        <button
          v-if="menuOpen && pushOff()"
          type="button"
          class="dali-menu-item"
          @click="enablePush"
        >
          {{ t('NOTICES.ENABLE_MENU') }}
        </button>
        <button
          v-if="installPrompt"
          type="button"
          class="dali-menu-item"
          @click="install"
        >
          {{ t('INSTALL') }}
        </button>
        <template v-if="accounts.length > 1">
          <p class="px-4 pt-2 pb-1 m-0 text-xs text-slate-500">
            {{ t('ACCOUNTS') }}
          </p>
          <button
            v-for="account in accounts"
            :key="account.id"
            type="button"
            class="dali-menu-item"
            :class="{ 'font-semibold': account.id === accountId }"
            @click="switchAccount(account.id)"
          >
            {{ account.name }}
          </button>
        </template>
      </div>
    </header>
    <AppVersionBanner />

    <AssistantChat
      ref="chat"
      class="dali-chat"
      :context="{ page: 'dali_app' }"
      :auto-navigate="false"
      voice
      @loaded="onLoaded"
      @navigate="openPlatform"
    >
      <template #above-input="{ ask, busy }">
        <div
          v-if="shortcuts.length"
          class="flex gap-1.5 pb-2 -mx-1 px-1 overflow-x-auto"
        >
          <button
            v-for="shortcut in shortcuts"
            :key="shortcut.key"
            type="button"
            class="px-3 py-1.5 text-sm border rounded-full whitespace-nowrap border-slate-200 text-slate-700 hover:bg-slate-50 disabled:opacity-50 dark:border-slate-700 dark:text-slate-200 dark:hover:bg-slate-800"
            :disabled="busy"
            @click="ask(shortcut.prompt)"
          >
            {{ shortcut.label }}
          </button>
        </div>
      </template>
    </AssistantChat>
  </div>
</template>

<style scoped>
.dali-menu-item {
  @apply block w-full px-4 py-2 text-sm text-left text-slate-700 hover:bg-slate-50 dark:text-slate-200 dark:hover:bg-slate-700;
}
/* En el teléfono, el cuadro de texto a 16px para que iOS no haga zoom. */
.dali-chat ::v-deep textarea {
  font-size: 16px;
}
.dali-chat ::v-deep footer {
  padding-bottom: calc(0.75rem + env(safe-area-inset-bottom));
}
</style>
