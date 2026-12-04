<!--
  Informes › Análisis de conversaciones (2026-11-30; antes un recuadro al final de Inicio › Mi negocio). Pantalla
  propia porque va a crecer con más información y vistas. A pedido (cuesta tokens): se elige el período y cuántas
  conversaciones leer, y Dali encuentra de qué hablan, quejas, ventas que se escapan y clientes molestos.
  Lo ven los administradores, los roles que ven todos los Informes (Supervisor, Consulta) y a quienes autoricen
  (los mismos de Mi negocio: CaseSetting#business_summary_visible_to?). El último resultado del día se guarda en el
  navegador (caseMetricsCalc), el mismo que usaba Mi negocio.
-->
<script>
import CaseReportsAPI from 'dashboard/api/caseReports';
import {
  filtersKey,
  loadCalc,
  saveCalc,
} from 'dashboard/helper/caseMetricsCalc';
import AnalysisResult from './AnalysisResult.vue';

const T = 'CASE_TICKETS.BUSINESS_SUMMARY.ANALYSIS';
const CALC = 'conversation_analysis';
export const PERIODS = ['7d', '30d', 'month', 'last_month'];

// [desde, hasta] en segundos (epoch) del período, en la hora del navegador.
export const periodRange = (period, now = new Date()) => {
  const end = new Date(now);
  let start;
  let till = end;
  if (period === '30d') start = new Date(now.getTime() - 30 * 864e5);
  else if (period === 'month')
    start = new Date(now.getFullYear(), now.getMonth(), 1);
  else if (period === 'last_month') {
    start = new Date(now.getFullYear(), now.getMonth() - 1, 1);
    till = new Date(now.getFullYear(), now.getMonth(), 1);
  } else start = new Date(now.getTime() - 7 * 864e5);
  return [Math.floor(start / 1000), Math.floor(till / 1000)];
};

export default {
  name: 'ConversationAnalysis',
  PERIODS,
  components: { AnalysisResult },
  data() {
    return {
      period: '7d',
      sampleSize: 100,
      entry: null,
      loading: false,
    };
  },
  computed: {
    accountId() {
      return Number(this.$route.params.accountId);
    },
    calcKey() {
      return filtersKey({ period: this.period, sample: this.sampleSize });
    },
    changed() {
      return !!this.entry && this.entry.key !== this.calcKey;
    },
  },
  mounted() {
    this.entry = loadCalc(this.accountId, CALC);
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async analyze() {
      this.loading = true;
      this.sampleSize = Math.min(
        150,
        Math.max(10, Number(this.sampleSize) || 100)
      );
      const [from, to] = periodRange(this.period);
      try {
        const { data } = await CaseReportsAPI.analyzeConversations(
          { from, to },
          this.sampleSize
        );
        this.entry = saveCalc(
          this.accountId,
          CALC,
          this.calcKey,
          data.analysis
        );
      } catch (e) {
        this.$emitter.emit('newToastMessage', {
          message:
            (e.response && e.response.data && e.response.data.error) ||
            this.t('ERROR'),
          type: 'error',
        });
      } finally {
        this.loading = false;
      }
    },
  },
};
</script>

<template>
  <div class="flex flex-col w-full h-full p-6 overflow-y-auto">
    <div class="flex flex-col w-full max-w-5xl gap-5 mx-auto">
      <header>
        <h1 class="m-0 text-xl font-semibold text-slate-900 dark:text-slate-25">
          {{ t('PAGE_TITLE') }}
        </h1>
        <p class="m-0 mt-1 text-sm text-slate-500 dark:text-slate-400">
          {{ t('DESCRIPTION') }}
        </p>
      </header>

      <div
        class="flex flex-wrap items-end gap-3 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-100 dark:border-slate-700"
      >
        <label class="flex flex-col gap-1 text-xs text-slate-500">
          {{ t('PERIOD_LABEL') }}
          <select v-model="period" class="!mb-0 !h-8 !py-0 text-sm !w-44">
            <option v-for="p in $options.PERIODS" :key="p" :value="p">
              {{ t(`PERIODS.${p}`) }}
            </option>
          </select>
        </label>
        <label class="flex flex-col gap-1 text-xs text-slate-500">
          {{ t('SAMPLE_LABEL') }}
          <input
            v-model.number="sampleSize"
            type="number"
            min="10"
            max="150"
            step="10"
            class="!mb-0 !w-20 !h-8 !py-0 text-sm"
          />
        </label>
        <woot-button
          size="small"
          icon="wand"
          :is-loading="loading"
          data-test="analysis-run"
          @click="analyze"
        >
          {{ entry ? t('RUN_AGAIN') : t('RUN') }}
        </woot-button>
        <span v-if="changed" class="text-xs text-amber-700">
          {{ t('CHANGED') }}
        </span>
      </div>

      <AnalysisResult
        v-if="entry && entry.data"
        :analysis="entry.data"
        :account-id="accountId"
      />
      <p v-else-if="!loading" class="m-0 text-sm text-slate-500">
        {{ t('NOT_YET') }}
      </p>
      <p v-else class="m-0 text-sm text-slate-500">{{ t('RUNNING') }}</p>
    </div>
  </div>
</template>
