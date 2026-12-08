<!--
  @tickets_cases — «Mi resumen» (página Inicio): ¿qué tengo que hacer hoy?
  Donde aterriza cada usuario al iniciar sesión (salvo que en su perfil elija otra
  página). 2026-12-04: sin la pestaña «Resumen», que repetía Mi día (lo más urgente y
  la agenda de hoy). Pestañas: Mi día (la principal; arriba, conversaciones que esperan
  tu respuesta y casos que piden algo: SLA, etapas listas, promesas de pago) · Tareas ·
  Notificaciones · Cómo voy (Mi semana + Reglas de uso). Arriba a la derecha, «Mi capacitación».
-->
<script>
import { mapGetters } from 'vuex';
import { getUserAccess } from 'dashboard/helper/accessHelper';
import MySummaryAPI from 'dashboard/api/mySummary';
import AcademyAPI from 'dashboard/api/academy'; // botón «Mi capacitación» con su avance
import { TRAINING, modulesOf } from 'dashboard/views/academy/academyHelpers';
import { formatDay } from 'dashboard/helper/caseCommercial';
import Tasks from '../Tasks.vue';
import NotificationsView from 'dashboard/routes/dashboard/notifications/components/NotificationsView.vue';
import UsageRulesAudit from './usageRules/UsageRulesAudit.vue';

// Pestañas de Mi resumen, en orden. Va en la dirección (?tab=…).
// 2026-12-04: sin la pestaña «Resumen» (repetía Mi día). Mi día es la principal y arriba trae lo que no está en
// ella (conversaciones que esperan y casos que piden algo); «rules» = «Cómo voy»: Mi semana + Reglas de uso.
const TABS = ['my_day', 'tasks', 'notifications', 'rules'];

const T = 'CASE_TICKETS.HOME';

export default {
  name: 'MySummary',
  components: { Tasks, NotificationsView, UsageRulesAudit },
  data() {
    return {
      isLoading: true,
      summary: null,
      showCases: false, // la lista de «casos que piden algo» abierta
      training: null, // { done, total } de Mi capacitación
    };
  },
  computed: {
    ...mapGetters({
      currentUser: 'getCurrentUser',
      isFeatureEnabledonAccount: 'accounts/isFeatureEnabledonAccount',
      getAccount: 'accounts/getAccount',
      notificationMeta: 'notifications/getMeta',
    }),
    trainingLabel() {
      const { done, total } = this.training || {};
      return total && done < total
        ? this.t('ONBOARDING.BUTTON', { done, total })
        : this.t('ONBOARDING.BUTTON_DONE');
    },
    unreadNotifications() {
      return Number(this.notificationMeta.unreadCount) || 0;
    },
    accountLoaded() {
      return !!this.getAccount(this.accountId)?.features;
    },
    accountId() {
      return this.$route.params.accountId;
    },
    hasCases() {
      return this.isFeatureEnabledonAccount(this.accountId, 'case_management');
    },
    // Pestañas Mi día | Tareas | Notificaciones | Cómo voy, incrustadas. Van en la dirección
    // (?tab=tasks …) para que recargar o regresar no la pierda; sin tab (o ?tab=summary de las
    // ligas viejas), Mi día.
    tab() {
      const { tab } = this.$route.query;
      return this.hasCases && TABS.includes(tab) ? tab : 'my_day';
    },
    tabIndex() {
      return TABS.indexOf(this.tab);
    },
    // «Mario Duarte · mduarte@… · Administrador · Cuenta: Acme Inc».
    whoAmI() {
      const user = this.currentUser || {};
      const access = getUserAccess(user, this.accountId);
      const roleKey = (access.role || 'administrator').toUpperCase();
      const role = this.$t(`ACCESS_ROLES.ROLES.${roleKey}`);
      const account = this.getAccount(this.accountId)?.name;
      return [
        user.name,
        user.email,
        role,
        account && this.t('WHO_ACCOUNT', { name: account }),
      ]
        .filter(Boolean)
        .join(' · ');
    },
    greeting() {
      const h = new Date().getHours();
      let key = 'EVENING';
      if (h < 12) key = 'MORNING';
      else if (h < 19) key = 'AFTERNOON';
      const name = (this.currentUser.name || '').split(' ')[0];
      return this.t(`GREETING.${key}`, { name });
    },
    conversations() {
      return (this.summary && this.summary.conversations) || {};
    },
    cases() {
      return (this.summary && this.summary.cases) || {};
    },
    hasCaseBlock() {
      return this.casesCount > 0;
    },
    // Casos que piden algo: SLA en riesgo o vencido, listos para pasar de etapa, promesas de pago.
    casesCount() {
      const c = this.cases;
      return (
        (c.sla_count || (c.sla || []).length) +
        (c.ready || []).length +
        (c.promises || []).length
      );
    },
    waitingCount() {
      return this.conversations.waiting_count || 0;
    },
    weekRows() {
      const w = this.summary && this.summary.week;
      if (!w) return [];
      return ['cases_done', 'tasks_done', 'won']
        .map(key => ({
          key,
          now: w.this_week[key] || 0,
          before: w.last_week[key] || 0,
        }))
        .filter(r => r.key !== 'won' || r.now || r.before);
    },
  },
  watch: {
    // Sin el módulo de casos, «Inicio» no tiene sentido: a Conversaciones.
    accountLoaded: {
      immediate: true,
      handler(loaded) {
        if (!loaded) return;
        if (!this.hasCases) this.$router.replace({ name: 'home' });
        else this.load();
      },
    },
  },
  mounted() {
    this.$store.dispatch('caseTickets/fetchSettings');
    this.loadTraining();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    // El avance de Mi capacitación para el botón; si falla, el botón sale sin contador.
    async loadTraining() {
      try {
        const { data } = await AcademyAPI.get();
        // Lo mismo que dice la pestaña «Mi capacitación» (sin la Bienvenida).
        const mods = modulesOf(data.modules, TRAINING);
        this.training = {
          done: mods.reduce((sum, mod) => sum + mod.done, 0),
          total: mods.reduce((sum, mod) => sum + mod.total, 0),
        };
      } catch (_e) {
        this.training = null;
      }
    },
    openTraining() {
      this.$router.push({
        name: 'academy',
        params: { accountId: this.accountId },
        query: { tab: 'training' },
      });
    },
    async load() {
      this.isLoading = true;
      try {
        const { data } = await MySummaryAPI.get();
        this.summary = data;
      } finally {
        this.isLoading = false;
      }
    },
    waitingFor(ts) {
      const minutes = Math.max(0, Math.round((Date.now() / 1000 - ts) / 60));
      if (minutes < 60) return this.t('WAITING_MIN', { count: minutes });
      const hours = Math.round(minutes / 60);
      if (hours < 24) return this.t('WAITING_HOURS', { count: hours });
      return this.t('WAITING_DAYS', { count: Math.round(hours / 24) });
    },
    formatDayLabel(day) {
      return formatDay(day);
    },
    money(row) {
      if (row.amount === null || row.amount === undefined) return '';
      return `${Number(row.amount).toLocaleString()} ${row.currency || ''}`;
    },
    delta(row) {
      const diff = row.now - row.before;
      if (!diff) return '';
      return diff > 0 ? `+${diff}` : `${diff}`;
    },
    openCase(id) {
      this.$router.push({ name: 'gestorTickets_detail', params: { id } });
    },
    openConversation(id) {
      this.$router.push(`/app/accounts/${this.accountId}/conversations/${id}`);
    },
    setTab(index) {
      const tab = index > 0 ? TABS[index] : undefined; // Mi día va sin ?tab
      if (tab === this.$route.query.tab) return;
      // Sin `page`: la paginación es de cada pestaña.
      const { page, ...query } = this.$route.query;
      this.$router.replace({ query: { ...query, tab } });
    },
    goConversations() {
      this.$router.push({ name: 'home' });
    },
  },
};
</script>

<template>
  <!-- min-w-0: la tabla ancha de Tareas no ensancha la página (si no, el encabezado se recorre al cambiar de pestaña) -->
  <div class="flex flex-col flex-1 min-w-0 min-h-0 overflow-hidden">
    <!-- Encabezado en dos renglones (2026-12-04): saludo + quién entró; pestañas + avisos de Mi día
         y «Mi capacitación». Lo de la derecha baja a otro renglón en pantalla chica. -->
    <div class="flex-shrink-0 w-full px-6 pt-4">
      <header class="flex flex-wrap items-baseline gap-x-3 gap-y-0.5">
        <h1
          class="m-0 text-xl font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ greeting }}
        </h1>
        <!-- Con quién entraste: nombre, correo, rol y cuenta (2026-12-03). -->
        <span
          class="text-xs truncate text-slate-500 dark:text-slate-400"
          data-test="who-am-i"
        >
          {{ whoAmI }}
        </span>
      </header>
      <div class="flex flex-wrap items-center gap-x-4 gap-y-2 mt-1">
        <woot-tabs
          v-if="hasCases"
          class="summary-tabs"
          :index="tabIndex"
          @change="setTab"
        >
          <woot-tabs-item
            :index="0"
            :name="t('TAB_MY_DAY')"
            :show-badge="false"
          />
          <woot-tabs-item
            :index="1"
            :name="t('TAB_TASKS')"
            :show-badge="false"
          />
          <woot-tabs-item
            :index="2"
            :name="t('TAB_NOTIFICATIONS')"
            :count="unreadNotifications"
            :show-badge="unreadNotifications > 0"
          />
          <woot-tabs-item
            :index="3"
            :name="t('TAB_RULES')"
            :show-badge="false"
          />
        </woot-tabs>
        <div class="flex flex-wrap items-center gap-2 ml-auto">
          <template v-if="tab === 'my_day'">
            <button
              v-if="waitingCount"
              type="button"
              class="summary-pill summary-pill--warn"
              data-test="summary-waiting"
              @click="goConversations"
            >
              {{ t('STRIP.CONVERSATIONS', { count: waitingCount }) }}
            </button>
            <button
              v-if="hasCaseBlock"
              type="button"
              class="summary-pill summary-pill--alert"
              data-test="summary-cases"
              @click="showCases = !showCases"
            >
              {{ t('STRIP.CASES', { count: casesCount }) }}
              <fluent-icon
                :icon="showCases ? 'chevron-up' : 'chevron-down'"
                size="12"
              />
            </button>
          </template>
          <woot-button
            size="tiny"
            variant="smooth"
            color-scheme="secondary"
            icon="book"
            data-test="open-training"
            @click="openTraining"
          >
            {{ trainingLabel }}
          </woot-button>
        </div>
      </div>
    </div>

    <!-- Mi día (la principal). Sus avisos (conversaciones que esperan tu respuesta y casos que
         piden algo: SLA, pasar de etapa, promesas de pago) van junto a las pestañas. -->
    <template v-if="tab === 'my_day'">
      <!-- «Casos que piden algo»: se despliega al picar su aviso. -->
      <div v-if="showCases && hasCaseBlock" class="flex-shrink-0 px-6 pt-2">
        <!-- Mis casos -->
        <section class="home-card">
          <div class="home-card__head">
            <h2>{{ t('CASES') }}</h2>
          </div>
          <template v-if="(cases.sla || []).length">
            <h3 class="home-card__sub">
              {{ t('CASES_SLA', { count: cases.sla_count }) }}
            </h3>
            <ul class="home-list">
              <li
                v-for="c in cases.sla"
                :key="`s-${c.id}`"
                @click="openCase(c.id)"
              >
                <span class="home-list__title">{{ c.title }}</span>
                <span class="home-list__meta">
                  {{ c.folio }}
                  <span class="home-chip home-chip--alert">{{
                    t(`SLA.${c.sla_status}`)
                  }}</span>
                </span>
              </li>
            </ul>
          </template>
          <template v-if="(cases.ready || []).length">
            <h3 class="home-card__sub">{{ t('CASES_READY') }}</h3>
            <ul class="home-list">
              <li
                v-for="c in cases.ready"
                :key="`r-${c.id}`"
                @click="openCase(c.id)"
              >
                <span class="home-list__title">{{ c.title }}</span>
                <span class="home-list__meta">
                  {{ c.folio }} ·
                  {{
                    t(c.needs_doc ? 'READY_DOC' : 'READY_NEXT', {
                      stage: c.stage,
                      next: c.next,
                    })
                  }}
                </span>
              </li>
            </ul>
          </template>
          <template v-if="(cases.promises || []).length">
            <h3 class="home-card__sub">{{ t('CASES_PROMISES') }}</h3>
            <ul class="home-list">
              <li
                v-for="c in cases.promises"
                :key="`p-${c.id}`"
                @click="openCase(c.id)"
              >
                <span class="home-list__title">{{ c.title }}</span>
                <span class="home-list__meta">
                  {{ c.folio }} · {{ money(c) }} · {{ formatDayLabel(c.on) }}
                </span>
              </li>
            </ul>
          </template>
        </section>
      </div>
      <Tasks key="my_day" embedded class="!h-auto flex-1 min-h-0" />
    </template>
    <!-- Tareas: Mías · Que se repiten · No asignadas · Todas; ?view= elige la de adentro. -->
    <Tasks
      v-else-if="tab === 'tasks'"
      key="tasks"
      embedded
      with-tabs
      :start-tab="$route.query.view || 'mine'"
      class="!h-auto flex-1 min-h-0"
    />

    <!-- Cómo voy: Mi semana y las Reglas de uso (o el equipo, según mi rol). -->
    <UsageRulesAudit v-else-if="tab === 'rules'">
      <!-- Mis números de la semana -->
      <section v-if="weekRows.length" class="home-card">
        <div class="home-card__head">
          <h2>{{ t('WEEK') }}</h2>
        </div>
        <div class="grid grid-cols-3 gap-3">
          <div v-for="r in weekRows" :key="r.key" class="flex flex-col">
            <span
              class="text-2xl font-semibold text-slate-800 dark:text-slate-100"
              >{{ r.now }}</span
            >
            <span class="text-xs text-slate-500 dark:text-slate-400">
              {{ t(`WEEK_ROWS.${r.key}`) }}
            </span>
            <span class="text-[11px] text-slate-400 dark:text-slate-500">
              {{ t('WEEK_BEFORE', { count: r.before }) }}
              <strong v-if="delta(r)">{{ delta(r) }}</strong>
            </span>
          </div>
        </div>
      </section>
      <!-- Análisis de sus propias conversaciones con Dali (Cases::Ai::ReviewAccess: cada quien el suyo). -->
      <router-link
        :to="{
          name: 'conversation_analysis',
          params: { accountId: $route.params.accountId },
        }"
        class="flex items-center gap-3 home-card hover:border-woot-300"
        data-test="self-analysis-link"
      >
        <fluent-icon icon="wand" size="18" class="text-woot-500" />
        <span class="flex flex-col">
          <strong class="text-sm text-slate-800 dark:text-slate-100">
            {{ $t('CASE_TICKETS.BUSINESS_SUMMARY.ANALYSIS.SELF_LINK') }}
          </strong>
          <span class="text-xs text-slate-500 dark:text-slate-400">
            {{ $t('CASE_TICKETS.BUSINESS_SUMMARY.ANALYSIS.SELF_LINK_HINT') }}
          </span>
        </span>
      </router-link>
    </UsageRulesAudit>

    <!-- Notificaciones: la misma página de siempre (/notifications). -->
    <NotificationsView
      v-else-if="tab === 'notifications'"
      class="summary-notifications !h-auto flex-1 min-h-0 w-full px-6"
    />
  </div>
</template>

<style lang="scss" scoped>
/* En su página, «Marcar todo como hecho» flota en la esquina; aquí taparía
   «Resumen del negocio»: va en su lugar, arriba de la lista. */
.summary-notifications ::v-deep .button--fixed-top {
  @apply static flex ml-auto mb-2;
}

.home-card {
  @apply flex flex-col gap-2 p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700;

  h2 {
    @apply m-0 text-sm font-semibold text-slate-800 dark:text-slate-100;
  }
}

.home-card__head {
  @apply flex items-center justify-between;
}

.home-card__link {
  @apply text-xs text-woot-600 hover:underline dark:text-woot-300;
}

.home-card__sub {
  @apply m-0 mt-1 text-xs font-semibold uppercase tracking-wide text-slate-500 dark:text-slate-400;
}

.home-card__empty {
  @apply m-0 text-sm text-slate-400 dark:text-slate-500;
}

.home-list {
  @apply flex flex-col p-0 m-0 list-none;

  li {
    @apply flex flex-col gap-0.5 px-2 py-1.5 -mx-2 rounded cursor-pointer hover:bg-slate-50 dark:hover:bg-slate-700/50;
  }
}

.home-list__title {
  @apply text-sm text-slate-800 truncate dark:text-slate-100;
}

.home-list__meta {
  @apply flex flex-wrap items-center gap-1.5 text-xs text-slate-500 dark:text-slate-400;
}

.home-chip {
  @apply px-1.5 py-0.5 text-[10px] rounded-full bg-slate-100 text-slate-600 dark:bg-slate-700 dark:text-slate-300;
}

.home-chip--warn {
  @apply bg-amber-100 text-amber-800 dark:bg-amber-900/40 dark:text-amber-200;
}

.summary-tabs {
  @apply flex-shrink-0;
}

.summary-pill {
  @apply inline-flex items-center gap-1 px-3 py-1 text-xs font-medium rounded-full;
}

.summary-pill--warn {
  @apply bg-amber-100 text-amber-800 hover:bg-amber-200 dark:bg-amber-900/40 dark:text-amber-200;
}

.summary-pill--alert {
  @apply bg-red-100 text-red-800 hover:bg-red-200 dark:bg-red-900/40 dark:text-red-300;
}

.home-chip--alert {
  @apply bg-red-100 text-red-800 dark:bg-red-900/40 dark:text-red-300;
}
</style>
