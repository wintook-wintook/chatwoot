<!--
  Reglas de uso (N-REGLAS) — Inicio › Mi resumen › Reglas de uso. Sin tabla:
  - Cada quien ve su tarjeta: anillo con su % y una barra por regla, con «Corregir».
  - Supervisor / administrador (con «todo» o «ver» en el área de la regla): arriba cómo va el
    equipo en cada regla y abajo una tarjeta por persona, la que va peor primero, con solo lo que
    incumple; al pulsarla se abre su detalle (el mismo que ve ella).
  Lo que se revisa lo decide Ajustes › Reglas de uso; quién ve a quién, el servidor.
-->
<script>
import { mapGetters } from 'vuex';
import UsageRulesAuditAPI from 'dashboard/api/usageRulesAudit';
import Thumbnail from 'dashboard/components/widgets/Thumbnail.vue';
import ScoreRing from './ScoreRing.vue';
import { scoreTone, ruleScore, TONE_TEXT, TONE_BAR } from './scoreTone';

const T = 'CASE_TICKETS.USAGE_RULES';

export default {
  name: 'UsageRulesAudit',
  components: { ScoreRing, Thumbnail },
  data() {
    return {
      report: null,
      loading: false,
      error: false,
      teamId: '',
      onlyFailing: false,
      selectedId: null,
      fixing: null, // { rule, person }
      items: [],
      itemsLoading: false,
    };
  },
  computed: {
    ...mapGetters({
      teams: 'teams/getTeams',
      currentRole: 'getCurrentRole',
    }),
    accountId() {
      return this.$route.params.accountId;
    },
    rules() {
      return (this.report && this.report.rules) || [];
    },
    measured() {
      return this.rules.filter(r => !r.pending);
    },
    pendingRules() {
      return this.rules.filter(r => r.pending);
    },
    people() {
      return (this.report && this.report.people) || [];
    },
    teamView() {
      return !!(this.report && this.report.team_view);
    },
    me() {
      return this.people.find(p => p.me) || null;
    },
    // A quién se ve en detalle: la persona elegida o, sin vista de equipo, uno mismo.
    selected() {
      if (this.selectedId) {
        return this.people.find(p => p.user_id === this.selectedId) || null;
      }
      return this.teamView ? null : this.me;
    },
    teamRules() {
      const team = (this.report && this.report.team) || {};
      return this.measured
        .filter(r => team[r.key])
        .map(r => ({ ...r, check: team[r.key] }));
    },
    cards() {
      const list = this.people.map(p => ({
        ...p,
        failing: this.failingOf(p),
      }));
      return this.onlyFailing ? list.filter(p => p.failing.length) : list;
    },
    canConfigure() {
      return this.currentRole === 'administrator';
    },
  },
  mounted() {
    this.fetch();
    if (!this.teams.length) this.$store.dispatch('teams/get');
  },
  methods: {
    t(key, values) {
      return this.$t(`${T}.${key}`, values);
    },
    ruleName(key) {
      return this.t(`RULES.${key}.NAME`);
    },
    async fetch() {
      this.loading = true;
      this.error = false;
      try {
        const params = this.teamId ? { team_id: this.teamId } : {};
        const { data } = await UsageRulesAuditAPI.show(params);
        this.report = data;
      } catch {
        this.error = true;
      } finally {
        this.loading = false;
      }
    },
    tone(score) {
      return scoreTone(score);
    },
    textTone(score) {
      return TONE_TEXT[scoreTone(score)];
    },
    barTone(score) {
      return TONE_BAR[scoreTone(score)];
    },
    ruleScore(check) {
      return ruleScore(check);
    },
    // Lo que incumple una persona: [{ key, failing }], lo más grave primero.
    failingOf(person) {
      return this.measured
        .map(r => ({ key: r.key, check: person.rules[r.key] }))
        .filter(r => r.check && r.check.failing > 0)
        .map(r => ({ key: r.key, failing: r.check.failing }))
        .sort((a, b) => b.failing - a.failing);
    },
    open(person) {
      this.selectedId = person.user_id;
    },
    back() {
      this.selectedId = null;
    },
    async fix(rule, person) {
      this.fixing = { rule, person };
      this.items = [];
      this.itemsLoading = true;
      try {
        const { data } = await UsageRulesAuditAPI.items({
          rule,
          user_id: person.user_id,
        });
        this.items = data.items || [];
      } catch {
        this.items = [];
      } finally {
        this.itemsLoading = false;
      }
    },
    itemRoute(item) {
      const accountId = this.accountId;
      if (item.kind === 'case') {
        return {
          name: 'gestorTickets_detail',
          params: { accountId, id: item.id },
        };
      }
      if (item.kind === 'conversation') {
        return {
          name: 'inbox_conversation',
          params: { accountId, conversation_id: item.id },
        };
      }
      if (item.case_ticket_id) {
        return {
          name: 'gestorTickets_detail',
          params: { accountId, id: item.case_ticket_id },
        };
      }
      return {
        name: 'gestorTickets_tasks',
        params: { accountId },
        query: { tab: 'mine' },
      };
    },
    itemDate(item) {
      if (!item.at) return '';
      return new Date(item.at).toLocaleDateString(undefined, {
        day: 'numeric',
        month: 'short',
      });
    },
    tolerance(rule) {
      return rule.unit
        ? this.t(`AUDIT.TOLERANCE.${rule.unit}`, { n: rule.value })
        : '';
    },
    goSettings() {
      this.$router.push({
        name: 'gestorTickets_task_settings',
        params: { accountId: this.accountId },
        query: { tab: 'reglas' },
      });
    },
  },
};
</script>

<template>
  <div class="flex-1 min-h-0 overflow-auto">
    <div class="flex flex-col w-full max-w-6xl gap-5 px-6 py-5 mx-auto">
      <!-- Lo que pone arriba quien la usa (Mi resumen › Cómo voy: Mi semana). -->
      <slot />
      <p v-if="loading && !report" class="m-0 text-sm text-slate-400">
        {{ t('AUDIT.LOADING') }}
      </p>
      <p v-else-if="error" class="m-0 text-sm text-red-600">
        {{ t('AUDIT.ERROR') }}
      </p>
      <div
        v-else-if="report && !rules.length"
        class="p-4 text-sm bg-white border rounded-lg text-slate-600 dark:bg-slate-800 dark:text-slate-300 border-slate-100 dark:border-slate-700"
      >
        {{ t('AUDIT.NO_RULES') }}
        <woot-button
          v-if="canConfigure"
          size="small"
          variant="link"
          @click="goSettings"
        >
          {{ t('AUDIT.CONFIGURE') }}
        </woot-button>
      </div>

      <!-- ── Detalle de una persona (la propia o la elegida) ── -->
      <template v-else-if="selected">
        <button
          v-if="teamView"
          type="button"
          class="flex items-center self-start gap-1 text-sm text-woot-600 hover:underline"
          @click="back"
        >
          <fluent-icon icon="arrow-left" size="14" />
          {{ t('AUDIT.BACK') }}
        </button>
        <div
          class="flex flex-wrap items-center gap-4 p-5 bg-white border rounded-xl dark:bg-slate-800 border-slate-100 dark:border-slate-700"
          data-test="usage-person-detail"
        >
          <ScoreRing :score="selected.score" :size="80" />
          <div class="flex-1 min-w-0">
            <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
              {{
                selected.me
                  ? t('AUDIT.YOUR_SCORE')
                  : t('AUDIT.SCORE_OF', { name: selected.name })
              }}
            </p>
            <p
              class="m-0 text-lg font-semibold text-slate-800 dark:text-slate-100"
            >
              {{
                failingOf(selected).length
                  ? t('AUDIT.TO_FIX', {
                      n: failingOf(selected).reduce((s, r) => s + r.failing, 0),
                    })
                  : t('AUDIT.ALL_GOOD')
              }}
            </p>
          </div>
          <woot-button
            v-if="canConfigure"
            size="small"
            variant="clear"
            color-scheme="secondary"
            icon="settings"
            @click="goSettings"
          >
            {{ t('AUDIT.CONFIGURE') }}
          </woot-button>
        </div>

        <div class="grid gap-3 sm:grid-cols-2">
          <div
            v-for="rule in measured"
            :key="rule.key"
            class="flex flex-col gap-2 p-4 bg-white border rounded-xl dark:bg-slate-800 border-slate-100 dark:border-slate-700"
            :data-test="`usage-rule-${rule.key}`"
          >
            <template v-if="selected.rules[rule.key]">
              <div class="flex items-start justify-between gap-2">
                <p
                  class="m-0 text-sm font-medium text-slate-800 dark:text-slate-100"
                >
                  {{ ruleName(rule.key) }}
                </p>
                <span
                  class="text-sm font-semibold tabular-nums"
                  :class="textTone(ruleScore(selected.rules[rule.key]))"
                >
                  {{
                    selected.rules[rule.key].total
                      ? `${
                          selected.rules[rule.key].total -
                          Math.min(
                            selected.rules[rule.key].failing,
                            selected.rules[rule.key].total
                          )
                        }/${selected.rules[rule.key].total}`
                      : '—'
                  }}
                </span>
              </div>
              <div
                class="h-2 overflow-hidden rounded-full bg-slate-100 dark:bg-slate-700"
              >
                <div
                  class="h-full rounded-full"
                  :class="barTone(ruleScore(selected.rules[rule.key]))"
                  :style="{
                    width: `${ruleScore(selected.rules[rule.key]) || 0}%`,
                  }"
                />
              </div>
              <div class="flex items-center justify-between gap-2 text-xs">
                <span class="text-slate-500 dark:text-slate-400">
                  {{
                    selected.rules[rule.key].total
                      ? tolerance(rule)
                      : t('AUDIT.NOTHING_TO_CHECK')
                  }}
                </span>
                <woot-button
                  v-if="selected.rules[rule.key].failing"
                  size="tiny"
                  variant="smooth"
                  color-scheme="alert"
                  @click="fix(rule.key, selected)"
                >
                  {{ t('AUDIT.FIX', { n: selected.rules[rule.key].failing }) }}
                </woot-button>
                <span
                  v-else
                  class="flex items-center gap-1 text-green-600 dark:text-green-400"
                >
                  <fluent-icon icon="checkmark" size="12" />
                  {{ t('AUDIT.OK') }}
                </span>
              </div>
            </template>
            <template v-else>
              <p class="m-0 text-sm text-slate-500">{{ ruleName(rule.key) }}</p>
              <p class="m-0 text-xs text-slate-400">
                {{ t('AUDIT.NOT_VISIBLE') }}
              </p>
            </template>
          </div>
          <div
            v-for="rule in pendingRules"
            :key="rule.key"
            class="flex flex-col gap-1 p-4 border border-dashed rounded-xl border-slate-200 dark:border-slate-700"
          >
            <p class="m-0 text-sm text-slate-500">{{ ruleName(rule.key) }}</p>
            <p class="m-0 text-xs text-slate-400">{{ t('AUDIT.SOON') }}</p>
          </div>
        </div>
      </template>

      <!-- ── Vista de equipo ── -->
      <template v-else-if="teamView">
        <div class="flex flex-wrap items-center gap-3">
          <h2
            class="flex-1 m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
          >
            {{ t('AUDIT.TEAM_TITLE') }}
          </h2>
          <select
            v-if="teams.length"
            v-model="teamId"
            class="!mb-0 text-sm w-48"
            @change="fetch"
          >
            <option value="">{{ t('AUDIT.ALL_TEAMS') }}</option>
            <option v-for="tm in teams" :key="tm.id" :value="tm.id">
              {{ tm.name }}
            </option>
          </select>
          <label
            class="flex items-center gap-2 !mb-0 text-sm text-slate-600 dark:text-slate-300"
          >
            <input v-model="onlyFailing" type="checkbox" class="!mb-0" />
            {{ t('AUDIT.ONLY_FAILING') }}
          </label>
          <woot-button
            v-if="canConfigure"
            size="small"
            variant="clear"
            color-scheme="secondary"
            icon="settings"
            @click="goSettings"
          >
            {{ t('AUDIT.CONFIGURE') }}
          </woot-button>
        </div>

        <!-- Cómo va el equipo en cada regla: la que más cuesta, a la vista. -->
        <div
          class="grid gap-3 p-4 bg-white border rounded-xl dark:bg-slate-800 border-slate-100 dark:border-slate-700 sm:grid-cols-2 lg:grid-cols-3"
          data-test="usage-team-rules"
        >
          <div
            v-for="rule in teamRules"
            :key="rule.key"
            class="flex flex-col gap-1"
          >
            <div class="flex items-baseline justify-between gap-2">
              <span class="text-sm text-slate-700 dark:text-slate-200">
                {{ ruleName(rule.key) }}
              </span>
              <span
                class="text-sm font-semibold tabular-nums"
                :class="textTone(rule.check.score)"
              >
                {{ rule.check.score === null ? '—' : `${rule.check.score}%` }}
              </span>
            </div>
            <div
              class="h-2 overflow-hidden rounded-full bg-slate-100 dark:bg-slate-700"
            >
              <div
                class="h-full rounded-full"
                :class="barTone(rule.check.score)"
                :style="{ width: `${rule.check.score || 0}%` }"
              />
            </div>
            <span class="text-xs text-slate-500 dark:text-slate-400">
              {{
                rule.check.people_failing
                  ? t('AUDIT.PEOPLE_FAILING', { n: rule.check.people_failing })
                  : t('AUDIT.TEAM_OK')
              }}
            </span>
          </div>
        </div>

        <!-- Una tarjeta por persona, la que va peor primero. -->
        <div class="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
          <button
            v-for="p in cards"
            :key="p.user_id"
            type="button"
            class="flex flex-col gap-3 p-4 text-left bg-white border rounded-xl dark:bg-slate-800 border-slate-100 dark:border-slate-700 hover:border-woot-300 dark:hover:border-woot-600"
            :data-test="`usage-card-${p.user_id}`"
            @click="open(p)"
          >
            <div class="flex items-center gap-3">
              <Thumbnail :src="p.thumbnail" :username="p.name" size="36px" />
              <div class="flex-1 min-w-0">
                <p
                  class="m-0 text-sm font-semibold truncate text-slate-800 dark:text-slate-100"
                >
                  {{ p.name }}
                  <span v-if="p.me" class="font-normal text-slate-400">
                    · {{ t('AUDIT.ME') }}
                  </span>
                </p>
                <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
                  {{
                    p.failing.length
                      ? t('AUDIT.RULES_FAILING', { n: p.failing.length })
                      : t('AUDIT.ALL_GOOD')
                  }}
                </p>
              </div>
              <ScoreRing :score="p.score" :size="48" />
            </div>
            <div v-if="p.failing.length" class="flex flex-wrap gap-1.5">
              <span
                v-for="f in p.failing"
                :key="f.key"
                class="px-2 py-0.5 text-xs rounded-full bg-red-50 text-red-700 dark:bg-red-900/30 dark:text-red-300"
              >
                {{ f.failing }} · {{ t(`RULES.${f.key}.SHORT`) }}
              </span>
            </div>
            <span
              v-else
              class="flex items-center gap-1 text-xs text-green-600 dark:text-green-400"
            >
              <fluent-icon icon="checkmark" size="12" />
              {{ t('AUDIT.ALL_GOOD') }}
            </span>
          </button>
        </div>
        <p v-if="!cards.length" class="m-0 text-sm text-slate-500">
          {{ t('AUDIT.NOBODY_FAILING') }}
        </p>
      </template>
    </div>

    <!-- «Corregir»: lo que no cumple, con liga para arreglarlo. -->
    <woot-modal
      v-if="fixing"
      :show="!!fixing"
      :on-close="() => (fixing = null)"
      size="medium"
    >
      <div class="flex flex-col gap-3 p-6">
        <h3
          class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ ruleName(fixing.rule) }}
        </h3>
        <p class="m-0 text-sm text-slate-500 dark:text-slate-400">
          {{ fixing.person.me ? t('AUDIT.FIX_HINT') : fixing.person.name }}
        </p>
        <p v-if="itemsLoading" class="m-0 text-sm text-slate-400">
          {{ t('AUDIT.LOADING') }}
        </p>
        <ul
          v-else
          class="m-0 overflow-y-auto list-none border divide-y rounded-lg max-h-96 border-slate-100 dark:border-slate-700 divide-slate-100 dark:divide-slate-700"
        >
          <li v-for="item in items" :key="`${item.kind}-${item.id}`">
            <router-link
              :to="itemRoute(item)"
              class="flex items-center justify-between gap-3 px-3 py-2 text-sm hover:bg-slate-50 dark:hover:bg-slate-700/50"
              @click.native="fixing = null"
            >
              <span class="truncate text-slate-800 dark:text-slate-100">
                <span v-if="item.folio" class="text-slate-400">
                  {{ item.folio }} ·
                </span>
                {{ item.title || '—' }}
              </span>
              <span class="flex-shrink-0 text-xs text-slate-500">
                {{ itemDate(item) }}
              </span>
            </router-link>
          </li>
          <li v-if="!items.length" class="px-3 py-2 text-sm text-slate-500">
            {{ t('AUDIT.NOTHING') }}
          </li>
        </ul>
      </div>
    </woot-modal>
  </div>
</template>
