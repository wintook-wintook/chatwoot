<!--
  «Hay una versión nueva · Actualizar» (2026-11-30). Revisa al abrir y cada vez que se vuelve a la app
  (a lo más cada 5 minutos). Se usa en Dali y en Mi ruta.
-->
<script>
import { checkNewVersion, reloadApp } from 'dashboard/helper/appVersion';

const EVERY = 5 * 60 * 1000;

export default {
  name: 'AppVersionBanner',
  data() {
    return { available: false, lastCheck: 0 };
  },
  mounted() {
    this.check();
    document.addEventListener('visibilitychange', this.onVisible);
  },
  beforeDestroy() {
    document.removeEventListener('visibilitychange', this.onVisible);
  },
  methods: {
    onVisible() {
      if (document.visibilityState === 'visible') this.check();
    },
    async check() {
      if (this.available || Date.now() - this.lastCheck < EVERY) return;
      this.lastCheck = Date.now();
      this.available = await checkNewVersion();
    },
    reload: reloadApp,
  },
};
</script>

<template>
  <div
    v-show="available"
    class="flex items-center justify-between gap-2 px-3 py-2 text-sm bg-woot-50 text-woot-800 dark:bg-woot-900/40 dark:text-woot-100"
    data-test="update-banner"
  >
    <span>{{ $t('APP_UPDATE.AVAILABLE') }}</span>
    <button
      type="button"
      class="px-3 py-1 text-sm font-medium text-white rounded-md bg-woot-500 hover:bg-woot-600"
      @click="reload"
    >
      {{ $t('APP_UPDATE.RELOAD') }}
    </button>
  </div>
</template>
