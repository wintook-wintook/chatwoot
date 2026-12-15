<!--
  Aviso rojo «la IA está detenida» (Kontrolya::AiHealth, 2026-12-07): sale arriba en todas las pantallas cuando los
  agentes de IA y Dali no pueden contestar porque el OpenAI conectado dejó de servir (sin saldo o llave inválida). Sin
  OpenAI conectado no sale nada: conectarlo no es obligatorio (2026-12-15). Llega con la cuenta y por ActionCable solo cuando
  cambia: aquí no se consulta nada. «Qué hacer» abre los pasos según la causa.
-->
<script>
import { mapGetters } from 'vuex';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { useAccount } from 'dashboard/composables/useAccount';
import Banner from 'dashboard/components/ui/Banner.vue';

// 2026-12-15: solo con OpenAI conectado que dejó de servir; sin conectar no sale nada (Kontrolya::AiHealth::SHOWN).
const CAUSES = ['no_credits', 'invalid_key'];
const OPENAI_BILLING =
  'https://platform.openai.com/settings/organization/billing/overview';

export default {
  components: { Banner },
  setup() {
    const { isAdmin } = useAdmin();
    const { accountId } = useAccount();
    return { isAdmin, accountId };
  },
  data() {
    return { showSteps: false };
  },
  computed: {
    ...mapGetters({ getAccount: 'accounts/getAccount' }),
    health() {
      const account = this.getAccount(this.accountId);
      const health = account && account.ai_health;
      return health && CAUSES.includes(health.cause) ? health : null;
    },
    cause() {
      return this.health ? this.health.cause.toUpperCase() : '';
    },
    message() {
      const base = this.$t(`AI_HEALTH.CAUSES.${this.cause}`);
      const parts = [this.$t('AI_HEALTH.STOPPED', { cause: base })];
      if (this.sinceText) parts.push(this.sinceText);
      if (this.health.unanswered)
        parts.push(
          this.$t('AI_HEALTH.UNANSWERED', { count: this.health.unanswered })
        );
      return parts.join(' ');
    },
    sinceText() {
      const since = this.health && this.health.since;
      if (!since) return '';
      const date = new Date(since);
      if (Number.isNaN(date.getTime())) return '';
      const time = date.toLocaleTimeString([], {
        hour: '2-digit',
        minute: '2-digit',
      });
      const today = new Date().toDateString() === date.toDateString();
      const day = today
        ? this.$t('AI_HEALTH.TODAY')
        : date.toLocaleDateString([], { day: 'numeric', month: 'short' });
      return this.$t('AI_HEALTH.SINCE', { day, time });
    },
    steps() {
      const key = this.isAdmin ? 'ADMIN' : 'TEAM';
      return this.$t(`AI_HEALTH.STEPS.${this.cause}.${key}`);
    },
    goesToBilling() {
      return this.isAdmin && this.cause === 'NO_CREDITS';
    },
  },
  methods: {
    openIntegration() {
      this.showSteps = false;
      this.$router.push({
        name: 'settings_applications_integration',
        params: { accountId: this.accountId, integration_id: 'openai' },
      });
    },
    openBilling() {
      window.open(OPENAI_BILLING, '_blank', 'noopener,noreferrer');
    },
  },
};
</script>

<template>
  <div v-if="health" class="ai-health-banner">
    <Banner
      color-scheme="alert"
      :banner-message="message"
      :action-button-label="$t('AI_HEALTH.WHAT_TO_DO')"
      has-action-button
      @click="showSteps = !showSteps"
    />
    <div
      v-if="showSteps"
      class="px-4 py-3 text-sm border-b bg-red-50 border-red-200 text-slate-800 dark:bg-slate-800 dark:border-red-800 dark:text-slate-100"
    >
      <p class="mb-2 font-medium first-letter:uppercase">
        {{ $t(`AI_HEALTH.CAUSES.${cause}`) }}
      </p>
      <p class="mb-3 whitespace-pre-line">{{ steps }}</p>
      <div class="flex flex-wrap gap-2">
        <woot-button
          v-if="goesToBilling"
          size="small"
          color-scheme="alert"
          icon="open"
          @click="openBilling"
        >
          {{ $t('AI_HEALTH.OPEN_BILLING') }}
        </woot-button>
        <woot-button
          v-if="isAdmin"
          size="small"
          variant="smooth"
          color-scheme="secondary"
          @click="openIntegration"
        >
          {{ $t('AI_HEALTH.OPEN_INTEGRATION') }}
        </woot-button>
        <woot-button
          size="small"
          variant="clear"
          color-scheme="secondary"
          @click="showSteps = false"
        >
          {{ $t('AI_HEALTH.CLOSE') }}
        </woot-button>
      </div>
      <p class="mt-2 text-xs text-slate-500 dark:text-slate-400">
        {{ $t('AI_HEALTH.AUTO_CLEAR') }}
      </p>
    </div>
  </div>
</template>
