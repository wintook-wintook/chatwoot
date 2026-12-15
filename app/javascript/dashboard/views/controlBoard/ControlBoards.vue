<!--
  Informes › Tableros de control (Plan-Informes-BI BI1). El apartado donde se guardan los tableros: arriba un semáforo
  por área, luego cada área con sus indicadores (el dashboard lo GENERA el servidor: Bi::Board::Layout, con los
  números de quien lo abre). Filtro de periodo y vendedor, exportar a Excel, lo que proponen los indicadores para
  aprobar con un toque, y el detalle de cada indicador. En el celular es una sola columna. Aquí solo se ve y se escoge
  (el Administrador además fija arriba y reordena); armar, cambiar metas, compartir y borrar tableros es en Dali ·
  Constructor › Tableros («+ Nuevo tablero» y «Ajustar en el Constructor» llevan ahí). Se ve como se acomodó allá:
  «Lo principal» arriba, luego las secciones (o una por área) y cada tarjeta en su tamaño; «Ver: lo rojo primero»
  reordena sin cambiar lo guardado.
  ?board=<id>&indicator=<id> abre un tablero y el detalle de un indicador (ligas de Dali y de los avisos).
-->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import ControlBoardsAPI from 'dashboard/api/controlBoards';
import IndicatorCard from './IndicatorCard.vue';
import IndicatorDetail from './IndicatorDetail.vue';
import { colorOf } from './format';

const PERIODS = [
  'today',
  'this_week',
  'last_week',
  'this_month',
  'last_month',
  'last_30_days',
  'this_quarter',
  'last_quarter',
  'this_year',
  'last_year',
];

export default {
  name: 'ControlBoards',
  components: { IndicatorCard, IndicatorDetail },
  data() {
    return {
      list: null,
      layout: null,
      boardId: null,
      period: '',
      sellerId: '',
      loading: false,
      detailId: null,
      exporting: false,
      redFirst: false,
    };
  },
  computed: {
    ...mapGetters({ agents: 'agents/getAgents' }),
    boards() {
      return (this.list && this.list.boards) || [];
    },
    admin() {
      return !!(this.list && this.list.admin);
    },
    proposals() {
      return (this.list && this.list.proposals) || [];
    },
    boardProposals() {
      return this.proposals.filter(p => p.dashboard_id === this.boardId);
    },
    areas() {
      return (this.layout && this.layout.areas) || [];
    },
    periods() {
      return PERIODS;
    },
    filters() {
      const f = {};
      if (this.period) f.period = this.period;
      if (this.sellerId) f.seller_id = this.sellerId;
      return f;
    },
    builderPath() {
      return `/app/accounts/${this.$route.params.accountId}/constructor?tab=tableros`;
    },
    newBoardPath() {
      return `${this.builderPath}&board=new`;
    },
    editBoardPath() {
      return `${this.builderPath}&board=${this.boardId}`;
    },
    principal() {
      return this.sorted((this.layout && this.layout.principal) || []);
    },
    sections() {
      return ((this.layout && this.layout.sections) || [])
        .filter(s => s.indicators.length)
        .map(s => ({ ...s, indicators: this.sorted(s.indicators) }));
    },
  },
  watch: {
    '$route.query.board'(id) {
      if (id && Number(id) !== this.boardId) this.selectBoard(Number(id));
    },
    '$route.query.indicator'(id) {
      this.detailId = id ? Number(id) : null;
    },
  },
  mounted() {
    this.$store.dispatch('agents/get').catch(() => {});
    this.loadList();
  },
  methods: {
    t(key, params) {
      return this.$t(`CONTROL_BOARD.${key}`, params);
    },
    color(c) {
      return colorOf(c);
    },
    errorText(error) {
      return (
        (error.response && error.response.data && error.response.data.error) ||
        this.t('ERROR')
      );
    },
    async loadList() {
      try {
        const { data } = await ControlBoardsAPI.list();
        this.list = data;
        const wanted = Number(this.$route.query.board);
        const first = this.boards.find(b => b.id === wanted) || this.boards[0];
        if (first) await this.selectBoard(first.id);
        if (this.$route.query.indicator)
          this.detailId = Number(this.$route.query.indicator);
      } catch (error) {
        useAlert(this.errorText(error));
      }
    },
    async selectBoard(id) {
      this.boardId = id;
      if (Number(this.$route.query.board) !== id) {
        this.$router
          .replace({ query: { ...this.$route.query, board: id } })
          .catch(() => {});
      }
      await this.loadBoard();
    },
    async loadBoard(refresh = false) {
      if (!this.boardId) return;
      this.loading = true;
      try {
        const params = { ...this.filters };
        if (refresh) params.refresh = 1;
        const { data } = await ControlBoardsAPI.board(this.boardId, params);
        this.layout = data;
      } catch (error) {
        useAlert(this.errorText(error));
      } finally {
        this.loading = false;
      }
    },
    openDetail(card) {
      this.detailId = card.id;
      this.$router
        .replace({ query: { ...this.$route.query, indicator: card.id } })
        .catch(() => {});
    },
    closeDetail() {
      this.detailId = null;
      const query = { ...this.$route.query };
      delete query.indicator;
      this.$router.replace({ query }).catch(() => {});
    },
    async changed() {
      const { data } = await ControlBoardsAPI.list();
      this.list = data;
      await this.loadBoard(true);
    },
    // «Lo rojo primero»: rojo, amarillo, aprendiendo, verde, gris; sin tocar el orden guardado.
    sorted(cards) {
      if (!this.redFirst) return cards;
      const rank = { red: 0, yellow: 1, learning: 2, green: 3, gray: 4 };
      return [...cards].sort(
        (a, b) => (rank[a.color] ?? 5) - (rank[b.color] ?? 5)
      );
    },
    sectionName(section) {
      if (section.name) return section.name;
      if (section.area) return this.t(`AREAS.${section.area}`);
      return this.t('OTHER_SECTION');
    },
    span(card) {
      return {
        small: 'lg:col-span-2',
        medium: 'lg:col-span-3',
        large: 'md:col-span-2 lg:col-span-6',
      }[card.size || 'medium'];
    },
    async decide(item, approve) {
      try {
        if (approve) await ControlBoardsAPI.approve(item.id);
        else await ControlBoardsAPI.reject(item.id);
        useAlert(approve ? this.t('APPROVED') : this.t('REJECTED'));
        await this.changed();
      } catch (error) {
        useAlert(this.errorText(error));
      }
    },
    async exportBoard() {
      this.exporting = true;
      try {
        const { data } = await ControlBoardsAPI.exportFile(
          this.boardId,
          this.filters
        );
        const url = window.URL.createObjectURL(new Blob([data]));
        const link = document.createElement('a');
        link.href = url;
        link.download = `${
          (this.layout && this.layout.board.name) || 'tablero'
        }.xlsx`;
        link.click();
        window.URL.revokeObjectURL(url);
      } catch (error) {
        useAlert(this.t('ERROR'));
      } finally {
        this.exporting = false;
      }
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 w-full h-full overflow-y-auto bg-slate-25 dark:bg-slate-900"
  >
    <header
      class="flex flex-wrap items-start justify-between gap-3 px-4 pt-5 pb-3 md:px-6"
    >
      <div class="min-w-0">
        <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
          {{ t('TITLE') }}
        </h1>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{ t('SUBTITLE') }}
        </p>
      </div>
      <router-link
        v-if="admin"
        :to="builderPath"
        class="flex items-center gap-1 text-sm font-medium text-woot-600 hover:underline"
      >
        <fluent-icon icon="wand" size="16" />
        {{ t('BUILD_WITH_DALI') }}
      </router-link>
    </header>

    <div v-if="list && !boards.length" class="px-4 pb-6 md:px-6">
      <p
        class="p-3 m-0 mb-4 text-sm bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      >
        {{ admin ? t('EMPTY_ADMIN') : t('EMPTY') }}
      </p>
      <router-link
        v-if="admin"
        :to="newBoardPath"
        class="inline-flex items-center gap-1 px-3 py-1.5 text-sm font-medium text-white rounded-lg bg-woot-500 hover:bg-woot-600"
      >
        <fluent-icon icon="wand" size="16" />
        {{ t('FIRST_BOARD') }}
      </router-link>
    </div>

    <template v-if="boards.length">
      <div class="flex flex-wrap items-center gap-2 px-4 md:px-6">
        <button
          v-for="board in boards"
          :key="board.id"
          type="button"
          class="flex items-center gap-1 px-3 py-1 text-sm border rounded-full"
          :class="
            board.id === boardId
              ? 'border-woot-500 bg-woot-50 text-woot-700'
              : 'border-slate-200 bg-white text-slate-700 dark:bg-slate-800 dark:text-slate-200'
          "
          @click="selectBoard(board.id)"
        >
          <span class="w-2 h-2 rounded-full" :class="color(board.color).dot" />
          {{ board.name }}
        </button>
        <router-link
          v-if="admin"
          :to="newBoardPath"
          class="flex items-center gap-1 px-3 py-1 text-sm border border-dashed rounded-full border-woot-300 text-woot-700 hover:bg-woot-50"
        >
          {{ t('NEW_BOARD') }}
        </router-link>
      </div>

      <div class="flex flex-wrap items-end gap-2 px-4 pt-3 md:px-6">
        <label class="flex flex-col text-xs">
          {{ t('PERIOD') }}
          <select
            v-model="period"
            class="!mb-0 !py-1 text-sm"
            @change="loadBoard(true)"
          >
            <option value="">{{ t('PERIOD_OWN') }}</option>
            <option v-for="p in periods" :key="p" :value="p">
              {{ t(`PERIODS.${p}`) }}
            </option>
          </select>
        </label>
        <label class="flex flex-col text-xs">
          {{ t('SELLER') }}
          <select
            v-model="sellerId"
            class="!mb-0 !py-1 text-sm"
            @change="loadBoard(true)"
          >
            <option value="">{{ t('EVERYONE') }}</option>
            <option v-for="agent in agents" :key="agent.id" :value="agent.id">
              {{ agent.name }}
            </option>
          </select>
        </label>
        <woot-button
          size="small"
          variant="smooth"
          icon="arrow-clockwise"
          :is-loading="loading"
          @click="loadBoard(true)"
        >
          {{ t('REFRESH') }}
        </woot-button>
        <woot-button
          size="small"
          variant="smooth"
          icon="arrow-download"
          :is-loading="exporting"
          @click="exportBoard"
        >
          {{ t('EXPORT') }}
        </woot-button>
        <router-link
          v-if="admin && layout"
          :to="editBoardPath"
          class="flex items-center gap-1 text-sm text-woot-600 hover:underline"
        >
          <fluent-icon icon="edit" size="14" />
          {{ t('EDIT_IN_BUILDER') }}
        </router-link>
      </div>

      <div v-if="layout" class="flex flex-wrap gap-2 px-4 pt-4 md:px-6">
        <span
          v-for="area in areas"
          :key="area.key"
          class="flex items-center gap-1 px-3 py-1 text-sm font-medium rounded-full"
          :class="[color(area.color).soft, color(area.color).text]"
        >
          {{ color(area.color).emoji }} {{ t(`AREAS.${area.key}`) }}
        </span>
      </div>

      <div v-if="boardProposals.length" class="px-4 pt-4 md:px-6">
        <div
          class="p-3 border rounded-lg border-amber-200 bg-amber-50 dark:bg-slate-800"
        >
          <p class="m-0 mb-2 text-sm font-semibold text-amber-800">
            {{ t('PROPOSALS', { n: boardProposals.length }) }}
          </p>
          <div
            v-for="item in boardProposals"
            :key="item.id"
            class="flex flex-wrap items-center gap-2 py-1 text-sm"
          >
            <span class="w-2 h-2 rounded-full" :class="color(item.color).dot" />
            <span class="flex-1 min-w-0 truncate">{{ item.title }}</span>
            <woot-button size="tiny" @click="decide(item, true)">
              {{ t('APPROVE') }}
            </woot-button>
            <woot-button
              size="tiny"
              variant="smooth"
              color-scheme="secondary"
              @click="decide(item, false)"
            >
              {{ t('REJECT') }}
            </woot-button>
          </div>
        </div>
      </div>

      <p v-if="loading && !layout" class="px-6 pt-4 m-0 text-sm text-slate-500">
        {{ t('LOADING') }}
      </p>
      <div
        v-if="layout"
        class="flex flex-col gap-5 px-4 pt-4 pb-8 md:px-6"
        :class="{ 'opacity-60': loading }"
      >
        <div class="flex items-center gap-2 text-xs">
          <span class="text-slate-500">{{ t('VIEW') }}</span>
          <button
            v-for="option in [false, true]"
            :key="String(option)"
            type="button"
            class="px-2.5 py-1 border rounded-full"
            :class="
              redFirst === option
                ? 'border-woot-500 bg-woot-50 text-woot-700'
                : 'border-slate-200 text-slate-600 dark:border-slate-600 dark:text-slate-300'
            "
            :data-test="option ? 'view-red-first' : 'view-my-order'"
            @click="redFirst = option"
          >
            {{ option ? t('VIEW_RED_FIRST') : t('VIEW_MY_ORDER') }}
          </button>
        </div>
        <p v-if="!areas.length" class="m-0 text-sm text-slate-500">
          {{ admin ? t('NO_INDICATORS_ADMIN') : t('NO_INDICATORS') }}
        </p>
        <section v-if="principal.length" data-test="board-principal">
          <h2
            class="flex items-center gap-1 m-0 mb-2 text-xs font-semibold tracking-wide uppercase text-amber-700 dark:text-amber-300"
          >
            <fluent-icon icon="star-emphasis" size="14" />
            {{ t('PRINCIPAL') }}
          </h2>
          <div class="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
            <IndicatorCard
              v-for="card in principal"
              :key="card.id"
              :card="card"
              size="small"
              @open="openDetail"
              @approve="decide($event, true)"
            />
          </div>
        </section>
        <section
          v-for="section in sections"
          :key="section.key"
          data-test="board-section"
        >
          <h2
            class="flex items-center gap-2 m-0 mb-2 text-sm font-semibold text-slate-700 dark:text-slate-200"
          >
            <span
              class="w-2.5 h-2.5 rounded-full"
              :class="color(section.color).dot"
            />
            {{ sectionName(section) }}
          </h2>
          <div class="grid gap-3 grid-flow-dense md:grid-cols-2 lg:grid-cols-6">
            <IndicatorCard
              v-for="card in section.indicators"
              :key="card.id"
              :card="card"
              :size="card.size || 'medium'"
              :class="span(card)"
              @open="openDetail"
              @approve="decide($event, true)"
            />
          </div>
        </section>
      </div>
    </template>

    <IndicatorDetail
      v-if="detailId"
      :key="detailId"
      :indicator-id="detailId"
      :filters="filters"
      :admin="admin"
      :builder-path="builderPath"
      @close="closeDetail"
      @changed="changed"
    />
  </div>
</template>
