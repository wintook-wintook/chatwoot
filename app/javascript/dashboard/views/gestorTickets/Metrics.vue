<!--
  @tickets_cases — Dashboard de Soporte. 2026-12-17: mismo estilo que los de Ventas,
  Órdenes y Proyectos.
    · «Hoy»: lo abierto (foto de hoy); cada tarjeta abre su lista.
    · «En el período»: lo que llegó y lo que se terminó (por el día en que se
      resolvió, aunque se haya creado antes), tiempos, cumplimiento y satisfacción.
    · Llegaron contra resueltos por día, y el reparto de lo que llegó en barras
      (un reparto sin datos no sale).
-->
<script>
import { mapGetters } from 'vuex';
import BarChart from 'dashboard/components/widgets/chart/BarChart';
import CaseClassSwitcher from './CaseClassSwitcher.vue'; // Plan-Casos E1
import CaseTypeSelect from './filters/CaseTypeSelect.vue'; // Plan-Casos E1.1
import { loadCaseState, saveCaseState } from '../../helper/caseClasses';
import {
  dashboardType,
  openCaseList,
  periodFilter,
} from 'dashboard/helper/caseListLinks';
// Plan-Casos E1.3 — mismo período que las Métricas comerciales.
import { dayString, formatRange } from 'dashboard/helper/caseMetricsPeriod';
import caseMetricsPeriodMixin from 'dashboard/mixins/caseMetricsPeriodMixin';
import CalendarPeriodPicker from './filters/CalendarPeriodPicker.vue';
import BarList from './commercial/metrics/BarList.vue';
import KpiTile from './commercial/metrics/KpiTile.vue';

const T = 'CASE_TICKETS.METRICS';
// Opciones de chart.js 2.9.
const DAILY_OPTIONS = {
  responsive: true,
  maintainAspectRatio: false,
  legend: { display: true, position: 'top', align: 'end' },
  scales: {
    xAxes: [{ gridLines: { drawOnChartArea: false } }],
    yAxes: [
      {
        ticks: { min: 0, beginAtZero: true, precision: 0 },
        gridLines: { drawOnChartArea: false },
      },
    ],
  },
};

export default {
  name: 'GestorTicketsMetrics',
  components: {
    BarChart,
    BarList,
    CaseClassSwitcher,
    CaseTypeSelect,
    CalendarPeriodPicker,
    KpiTile,
  },
  mixins: [caseMetricsPeriodMixin],
  props: {
    // Plan-Casos E1 — estas son las métricas de Soporte (ver ClassMetrics.vue).
    caseClass: { type: String, default: 'support' },
  },
  data() {
    return {
      caseTypeId: '', // Plan-Casos E1.1 — tipo junto al selector de clase
      assigneeId: '', // Plan-Casos E1.3 — responsable
      teamId: '', // Plan-Casos E1.3 — equipo
      shownRange: null,
      dailyOptions: DAILY_OPTIONS,
    };
  },
  computed: {
    ...mapGetters({
      metrics: 'caseTickets/getMetrics',
      uiFlags: 'caseTickets/getUIFlags',
      // ITIL es por tipo; Métricas es agregado de toda la cuenta, así que se
      // muestran los KPIs ITIL si al menos un tipo de la cuenta los usa.
      itilEnabled: 'caseTickets/getAnyTypeItilEnabled',
      agents: 'agents/getAgents',
      teams: 'teams/getTeams',
    }),
    isLoading() {
      return this.uiFlags.isFetchingList;
    },
    summary() {
      return (this.metrics && this.metrics.summary) || {};
    },
    rangeLabel() {
      return this.shownRange
        ? formatRange(this.shownRange.from, this.shownRange.to)
        : '';
    },
    // key que cambia con el período para forzar re-render de la gráfica
    chartKey() {
      return [this.period, this.customFrom, this.customTo].join('|');
    },
    todayTiles() {
      const s = this.summary;
      return [
        {
          key: 'OPEN',
          value: s.total_open || 0,
          open: {},
        },
        {
          key: 'SLA_OVERDUE',
          value: s.sla_overdue || 0,
          warn: s.sla_overdue > 0,
          open: { alert: true },
        },
        { key: 'SLA_AT_RISK', value: s.sla_at_risk || 0 },
        ...(this.itilEnabled
          ? [
              { key: 'OPEN_PROBLEMS', value: s.open_problems || 0 },
              { key: 'PENDING_CHANGES', value: s.pending_changes || 0 },
            ]
          : []),
      ];
    },
    periodTiles() {
      const s = this.summary;
      return [
        { key: 'CREATED', value: s.total || 0, open: 'created' },
        { key: 'RESOLVED', value: s.resolved_this_period || 0 },
        { key: 'COMPLIANCE', value: this.pct(s.sla_compliance_rate) },
        {
          key: 'FIRST_RESPONSE',
          value: this.minutesToText(s.avg_first_response_minutes),
        },
        {
          key: 'RESOLUTION',
          value: this.minutesToText(s.avg_resolution_minutes),
        },
        { key: 'REOPENED', value: s.reopened || 0 },
        {
          key: 'CSAT',
          value: s.csat_avg ? `${s.csat_avg} / 5` : '—',
          params: { count: s.csat_count || 0 },
        },
      ];
    },
    daily() {
      return (this.metrics && this.metrics.daily) || [];
    },
    hasDailyData() {
      return this.daily.some(d => d.created > 0 || d.resolved > 0);
    },
    dailyChartData() {
      return {
        labels: this.daily.map(d => this.shortDate(d.date)),
        datasets: [
          {
            label: this.t('DAILY_CREATED'),
            data: this.daily.map(d => d.created),
            backgroundColor: '#3b82f6',
            barPercentage: 0.7,
          },
          {
            label: this.t('DAILY_RESOLVED'),
            data: this.daily.map(d => d.resolved),
            backgroundColor: '#22c55e',
            barPercentage: 0.7,
          },
        ],
      };
    },
    // Reparto de lo que llegó en el período.
    breakdowns() {
      const m = this.metrics || {};
      const named = key => label => this.$t(`CASE_TICKETS.${key}.${label}`);
      return [
        this.block('BY_ASSIGNEE', m.by_assignee),
        this.block('BY_TYPE', m.by_type),
        this.block('BY_STATUS', m.by_status, named('STATUSES')),
        this.block('BY_PRIORITY', m.by_priority, named('PRIORITIES')),
        this.block('BY_CATEGORY', m.by_category),
        this.block('BY_SERVICE', m.by_service),
      ].filter(b => b.rows.length);
    },
  },
  // created y no mounted: el selector de tipo (hijo) avisa su tipo antes del
  // mounted, y con eso se guardaban los valores de entrada encima de lo que la
  // pantalla iba a recuperar (2026-12-17).
  created() {
    // Plan-Casos E1.2 — vuelve con el tipo y el período que dejaste.
    const st = loadCaseState(this.$route.params.accountId, this.caseClass);
    this.caseTypeId = dashboardType(st);
    const saved = st.metrics || {};
    this.restorePeriod(saved);
    this.assigneeId = saved.assigneeId || '';
    this.teamId = saved.teamId || '';
    this.$store.dispatch('agents/get');
    this.$store.dispatch('teams/get');
    this.fetch();
    this.$store.dispatch('caseTickets/fetchSettings'); // modo simple/ITIL
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    block(key, counts, label = k => k) {
      return {
        key,
        rows: Object.entries(counts || {})
          .filter(([, count]) => count > 0)
          .map(([name, count]) => ({ label: label(name), count })),
      };
    },
    fetch() {
      saveCaseState(this.$route.params.accountId, this.caseClass, {
        type: this.caseTypeId,
        metrics: {
          ...this.periodState(),
          assigneeId: this.assigneeId,
          teamId: this.teamId,
        },
      });
      const params = {};
      const r = this.periodRangeOf();
      this.shownRange = r;
      if (r) {
        // Días locales; el backend toma `date_to` completo (hasta el fin del día).
        params.date_from = dayString(r.from);
        params.date_to = dayString(new Date(r.to.getTime() - 1));
      }
      if (this.caseTypeId) params.case_type_id = this.caseTypeId;
      if (this.assigneeId) params.assignee_id = this.assigneeId;
      if (this.teamId) params.team_id = this.teamId;
      this.$store.dispatch('caseTickets/fetchMetrics', params);
    },
    onTypeChange(id) {
      this.caseTypeId = id;
      this.fetch();
    },
    // La lista con los mismos casos que suma la tarjeta.
    openList(open) {
      const filters =
        open === 'created'
          ? { status: '', ...periodFilter('created', this.shownRange) }
          : open;
      openCaseList(this.$router, this.$route.params.accountId, this.caseClass, {
        caseTypeId: this.caseTypeId,
        assigneeId: this.assigneeId,
        teamId: this.teamId,
        ...filters,
      });
    },
    pct(value) {
      return value === null || value === undefined ? '—' : `${value}%`;
    },
    // 45 min · 3 h 20 min · 2 d 4 h
    minutesToText(value) {
      if (value === null || value === undefined) return '—';
      const total = Math.round(value);
      const days = Math.floor(total / 1440);
      const hours = Math.floor((total % 1440) / 60);
      const minutes = total % 60;
      if (days >= 10 || (days && !hours))
        return this.t('DURATION.ONLY_DAYS', { d: days });
      if (days) return this.t('DURATION.DAYS', { d: days, h: hours });
      if (hours) return this.t('DURATION.HOURS', { h: hours, m: minutes });
      return this.t('DURATION.MINUTES', { m: minutes });
    },
    shortDate(day) {
      const [y, m, d] = String(day).split('-').map(Number);
      return new Date(y, m - 1, d).toLocaleDateString(undefined, {
        day: '2-digit',
        month: 'short',
      });
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 w-full h-full overflow-hidden bg-slate-25 dark:bg-slate-900"
  >
    <div
      class="flex flex-col flex-shrink-0 gap-3 px-6 py-4 bg-white border-b dark:bg-slate-900 border-slate-50 dark:border-slate-800/50"
    >
      <div
        class="flex flex-wrap items-center justify-between gap-3 [&_select]:!h-8 [&_select]:!py-0"
      >
        <div class="flex flex-wrap items-center gap-3">
          <!-- Plan-Casos E1 — el selector Comercial | Soporte es el título -->
          <CaseClassSwitcher
            :case-class="caseClass"
            :title="$t('CASE_TICKETS.CLASSES.SUPPORT.METRICS')"
          />
          <CaseTypeSelect
            :case-class="caseClass"
            :value="caseTypeId"
            @input="onTypeChange"
          />
        </div>
        <!-- E1.3 — responsable, equipo y período (el mismo que en Comercial) -->
        <div class="flex flex-wrap items-center gap-2">
          <select
            v-model="assigneeId"
            class="!mb-0 text-sm w-44"
            @change="fetch"
          >
            <option value="">
              {{ $t('CASE_TICKETS.FILTERS.ALL_AGENTS') }}
            </option>
            <option v-for="a in agents" :key="a.id" :value="a.id">
              {{ a.name }}
            </option>
          </select>
          <select v-model="teamId" class="!mb-0 text-sm w-40" @change="fetch">
            <option value="">{{ $t('CASE_TICKETS.FILTERS.ALL_TEAMS') }}</option>
            <option v-for="tm in teams" :key="tm.id" :value="tm.id">
              {{ tm.name }}
            </option>
          </select>
          <CalendarPeriodPicker
            :value="period"
            :from="customFrom"
            :to="customTo"
            @input="setPeriod"
            @custom="setCustom"
          />
        </div>
      </div>
      <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
        {{ t('HELP') }}
      </p>
    </div>

    <div
      v-if="isLoading && !metrics"
      class="flex items-center justify-center flex-1 text-slate-400 dark:text-slate-500"
    >
      {{ t('LOADING') }}
    </div>

    <div
      v-else-if="metrics"
      class="flex flex-col flex-1 gap-5 px-6 py-4 overflow-y-auto"
      :class="isLoading ? 'opacity-60' : ''"
    >
      <section class="flex flex-col gap-2" data-test="today">
        <h2
          class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ t('TODAY') }}
        </h2>
        <div class="grid gap-3 grid-cols-[repeat(auto-fit,minmax(190px,1fr))]">
          <KpiTile
            v-for="tile in todayTiles"
            :key="tile.key"
            :label="t(`TILES.${tile.key}.LABEL`)"
            :sub="t(`TILES.${tile.key}.SUB`)"
            :value="tile.value"
            :warn="tile.warn"
            :clickable="!!tile.open && tile.value > 0"
            @open="openList(tile.open)"
          />
        </div>
      </section>

      <section class="flex flex-col gap-2" data-test="period">
        <h2
          class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ t('IN_PERIOD', { range: rangeLabel }) }}
        </h2>
        <div class="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
          <KpiTile
            v-for="tile in periodTiles"
            :key="tile.key"
            :label="t(`TILES.${tile.key}.LABEL`)"
            :sub="t(`TILES.${tile.key}.SUB`, tile.params)"
            :value="tile.value"
            :clickable="!!tile.open && tile.value > 0"
            @open="openList(tile.open)"
          />
        </div>
      </section>

      <section
        class="flex-shrink-0 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
      >
        <h2
          class="m-0 mb-3 text-sm font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ t('DAILY') }}
        </h2>
        <div v-if="hasDailyData" class="chart-box">
          <BarChart
            :key="'daily' + chartKey"
            :collection="dailyChartData"
            :chart-options="dailyOptions"
          />
        </div>
        <p v-else class="m-0 text-sm text-slate-400 dark:text-slate-500">
          {{ t('EMPTY') }}
        </p>
      </section>

      <section
        v-if="breakdowns.length"
        class="flex flex-col gap-2"
        data-test="breakdowns"
      >
        <h2
          class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ t('BREAKDOWN') }}
        </h2>
        <div class="grid gap-3 lg:grid-cols-2">
          <BarList
            v-for="block in breakdowns"
            :key="block.key"
            :title="t(block.key)"
            :rows="block.rows"
          />
        </div>
      </section>
    </div>

    <div
      v-else
      class="flex items-center justify-center flex-1 text-slate-400 dark:text-slate-500"
    >
      {{ t('EMPTY') }}
    </div>
  </div>
</template>

<style lang="scss" scoped>
// vue-chartjs envuelve el canvas en un div propio sin altura → caía al default de 400px de
// chart.js. Fijamos la altura y forzamos ese div interno a 100%.
.chart-box {
  height: 16rem;

  ::v-deep > div {
    position: relative;
    height: 100% !important;
  }
}
</style>
