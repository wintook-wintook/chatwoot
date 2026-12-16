<!--
  IA de cortesía (2026-12-16, Kontrolya::AiTrial): en Integraciones › OpenAI. Una vez por cuenta el Administrador activa
  N días con la llave de Kontrolya (sin llave propia, o con la suya sin saldo / que ya no sirve). Activa: hasta cuándo.
  Usada: que conecte su OpenAI. Con su llave funcionando no sale nada.
-->
<script>
import { useAlert } from 'dashboard/composables';
import AiCourtesyAPI from 'dashboard/api/aiCourtesy';

export default {
  data() {
    return { courtesy: null, saving: false };
  },
  computed: {
    state() {
      return this.courtesy ? this.courtesy.state : '';
    },
    visible() {
      const c = this.courtesy;
      return !!c && c.state !== 'own' && (c.offer || c.state !== 'available');
    },
    failing() {
      const account = this.$store.getters['accounts/getAccount'](
        this.$route.params.accountId
      );
      return !!(account && account.ai_health);
    },
    untilText() {
      const value = this.courtesy && this.courtesy.until;
      if (!value) return '';
      const date = new Date(`${value}T12:00:00`);
      return date.toLocaleDateString(this.$i18n.locale || [], {
        day: 'numeric',
        month: 'long',
      });
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    async load() {
      try {
        const { data } = await AiCourtesyAPI.show();
        this.courtesy = data;
      } catch (error) {
        this.courtesy = null;
      }
    },
    async activate() {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.$t('AI_COURTESY.CONFIRM'))) return;
      this.saving = true;
      try {
        const { data } = await AiCourtesyAPI.activate();
        this.courtesy = data;
        useAlert(this.$t('AI_COURTESY.ACTIVATED', { days: data.days }));
        this.$store.dispatch('accounts/get');
      } catch (error) {
        const message = error.response && error.response.data;
        useAlert((message && message.error) || this.$t('AI_COURTESY.ERROR'));
        this.load();
      } finally {
        this.saving = false;
      }
    },
  },
};
</script>

<template>
  <div
    v-if="visible"
    class="w-full p-4 mb-4 border border-solid rounded-md bg-woot-25 border-woot-100 dark:bg-slate-800 dark:border-slate-700"
  >
    <h3 class="mb-1 text-base font-medium text-slate-800 dark:text-slate-100">
      {{ $t('AI_COURTESY.TITLE') }}
    </h3>
    <template v-if="courtesy.offer">
      <p class="mb-3 text-sm text-slate-700 dark:text-slate-200">
        {{
          $t(failing ? 'AI_COURTESY.OFFER_FAILING' : 'AI_COURTESY.OFFER', {
            days: courtesy.days,
          })
        }}
      </p>
      <woot-button
        size="small"
        color-scheme="primary"
        :is-loading="saving"
        @click="activate"
      >
        {{ $t('AI_COURTESY.ACTIVATE', { days: courtesy.days }) }}
      </woot-button>
    </template>
    <template v-else-if="state === 'active'">
      <p class="text-sm text-slate-700 dark:text-slate-200">
        {{
          $t('AI_COURTESY.ACTIVE', {
            date: untilText,
            days: courtesy.days_left,
          })
        }}
      </p>
      <p
        v-if="courtesy.over_own"
        class="mt-1 text-xs text-slate-500 dark:text-slate-400"
      >
        {{ $t('AI_COURTESY.ACTIVE_OVER_OWN') }}
      </p>
    </template>
    <p
      v-else-if="state === 'used'"
      class="text-sm text-slate-700 dark:text-slate-200"
    >
      {{ $t('AI_COURTESY.USED') }}
    </p>
  </div>
</template>
