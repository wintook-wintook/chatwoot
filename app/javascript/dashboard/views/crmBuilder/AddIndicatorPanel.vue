<!--
  Dali · Constructor › Tableros — paso 2, a la izquierda: «Agregar indicador» (2026-12-11). Dos pestañas: «Con Dali» (la
  plática: Dali busca la métrica, la prueba con datos reales y propone meta y colores) y «Escoger yo» (el catálogo por
  área con buscador). En las dos se ve el indicador en prueba con tus datos (valor, color, tendencia, cómo se calculó),
  se ajusta su meta y se agrega con un solo botón a la sección que se escoja del tablero que se está editando.
  El estado (plática e indicador en prueba) es el de GET /control_board_builder; cada cambio lo regresa con «state».
-->
<script>
import { useAlert } from 'dashboard/composables';
import ControlBoardsAPI from 'dashboard/api/controlBoards';
import ControlEditor from '../controlBoard/ControlEditor.vue';
import TrendBars from '../controlBoard/TrendBars.vue';
import { colorOf, formatValue } from '../controlBoard/format';

export default {
  name: 'AddIndicatorPanel',
  components: { ControlEditor, TrendBars },
  props: {
    state: { type: Object, required: true },
    sections: { type: Array, default: () => [] },
    boardName: { type: String, default: '' },
    saving: { type: Boolean, default: false },
  },
  emits: ['state', 'add'],
  data() {
    return {
      tab: this.state.available ? 'dali' : 'pick',
      draftText: '',
      sending: false,
      query: '',
      section: '',
    };
  },
  computed: {
    name() {
      return this.state.assistant_name || 'Dali';
    },
    messages() {
      return this.state.messages || [];
    },
    draft() {
      return this.state.draft;
    },
    preview() {
      return this.state.preview || {};
    },
    result() {
      return this.preview.result || {};
    },
    evaluation() {
      return this.preview.evaluation || {};
    },
    metrics() {
      return this.state.metrics || [];
    },
    periods() {
      return this.state.periods || [];
    },
    metric() {
      if (!this.draft) return null;
      const key = (this.draft.spec || {}).metric;
      return (
        this.metrics.find(m => m.key === key) || this.preview.metric || null
      );
    },
    starters() {
      return ['S1', 'S2', 'S3'].map(k => this.t(`STARTERS.${k}`));
    },
    color() {
      return colorOf(this.evaluation.color || 'gray');
    },
    companionKey() {
      return (this.draft && (this.draft.companion_spec || {}).metric) || '';
    },
    companionOptions() {
      if (!this.metric || this.metric.kind !== 'flow') return [];
      return this.metrics.filter(
        m =>
          m.kind === 'flow' &&
          m.unit === this.metric.unit &&
          m.key !== this.metric.key
      );
    },
    // El catálogo por área, filtrado por lo que se escribe.
    catalog() {
      const q = this.query.trim().toLowerCase();
      const groups = new Map();
      this.metrics
        .filter(
          m => !q || `${m.name} ${m.about || ''}`.toLowerCase().includes(q)
        )
        .forEach(m => {
          const key = m.group || 'sales';
          if (!groups.has(key)) groups.set(key, []);
          groups.get(key).push(m);
        });
      return [...groups.entries()].map(([key, list]) => ({ key, list }));
    },
    // La sección donde cae: la que se escogió o la del área de la métrica.
    sectionKey() {
      if (this.section) return this.section;
      const area = this.metric && this.metric.group;
      const byArea = this.sections.find(s => s.key === `area-${area}`);
      if (byArea) return byArea.key;
      return area ? `area-${area}` : (this.sections[0] || {}).key || '';
    },
  },
  watch: {
    messages() {
      this.scroll();
    },
  },
  mounted() {
    this.scroll();
  },
  methods: {
    t(key, params) {
      return this.$t(`CONTROL_BOARD.BUILDER.${key}`, params);
    },
    fmt(value) {
      return formatValue(
        value,
        this.metric ? this.metric.unit : 'count',
        this.result.currency
      );
    },
    errorText(error) {
      return (
        (error.response && error.response.data && error.response.data.error) ||
        this.$t('CONTROL_BOARD.ERROR')
      );
    },
    async send(text) {
      const content = (text || this.draftText).trim();
      if (!content || this.sending) return;
      this.sending = true;
      this.draftText = '';
      this.$emit('state', {
        ...this.state,
        messages: [...this.messages, { role: 'user', content }],
      });
      try {
        const { data } = await ControlBoardsAPI.builderSend(content);
        this.$emit('state', data);
      } catch (error) {
        useAlert(this.errorText(error));
      } finally {
        this.sending = false;
      }
    },
    async updateDraft(changes) {
      const draft =
        changes === null ? null : { ...(this.draft || {}), ...changes };
      try {
        const { data } = await ControlBoardsAPI.builderDraft(draft);
        this.$emit('state', data);
      } catch (error) {
        useAlert(this.errorText(error));
      }
    },
    startWith(key) {
      const metric = this.metrics.find(m => m.key === key);
      if (!metric) return;
      const spec = { metric: key };
      if (metric.kind === 'flow') spec.period = 'this_month';
      this.section = '';
      this.updateDraft({ title: metric.name, spec, control: null });
    },
    setSpec(field, value) {
      this.updateDraft({
        spec: { ...(this.draft.spec || {}), [field]: value },
      });
    },
    setCompanion(key) {
      const spec = key ? { metric: key, period: this.draft.spec.period } : null;
      this.updateDraft({ companion_spec: spec });
    },
    async reset() {
      const { data } = await ControlBoardsAPI.builderReset();
      this.$emit('state', data);
    },
    add() {
      this.$emit('add', { section: this.sectionKey });
      this.section = '';
    },
    sectionLabel(key) {
      const found = this.sections.find(s => s.key === key);
      if (found) return found.name;
      const area = key.replace('area-', '');
      return this.$t(`CONTROL_BOARD.AREAS.${area}`);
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
  <aside
    class="flex flex-col min-h-0 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
    data-test="add-indicator"
  >
    <header
      class="flex items-center gap-1 px-3 pt-3 border-b border-slate-100 dark:border-slate-700"
    >
      <h2 class="flex-1 m-0 mb-2 text-sm font-semibold">
        {{ t('ADD_TITLE') }}
      </h2>
    </header>
    <div class="flex gap-1 px-3 pt-2">
      <button
        v-for="key in ['dali', 'pick']"
        :key="key"
        type="button"
        class="flex-1 px-2 py-1.5 text-sm rounded-md"
        :class="
          tab === key
            ? 'bg-woot-50 text-woot-700 font-medium dark:bg-woot-900 dark:text-woot-100'
            : 'text-slate-600 hover:bg-slate-50 dark:text-slate-300'
        "
        :data-test="`add-indicator-tab-${key}`"
        @click="tab = key"
      >
        {{ key === 'dali' ? t('TAB_DALI', { name }) : t('TAB_PICK') }}
      </button>
    </div>

    <div class="flex flex-col flex-1 min-h-0 gap-3 p-3 overflow-y-auto">
      <template v-if="tab === 'dali'">
        <div
          ref="chat"
          class="flex flex-col gap-2 overflow-y-auto max-h-[30rem] min-h-[10rem]"
        >
          <p
            v-if="!state.available"
            class="p-2 m-0 text-sm rounded bg-amber-50 text-amber-800"
          >
            {{ t('NO_AI', { name }) }}
          </p>
          <p
            v-if="!messages.length"
            class="m-0 text-sm text-slate-600 dark:text-slate-300"
          >
            {{ t('INTRO', { name }) }}
          </p>
          <div
            v-for="(message, i) in messages"
            :key="i"
            class="max-w-[90%] px-3 py-2 text-sm rounded-lg whitespace-pre-line"
            :class="
              message.role === 'user'
                ? 'self-end bg-woot-500 text-white'
                : 'self-start bg-slate-50 dark:bg-slate-700 text-slate-800 dark:text-slate-100'
            "
          >
            {{ message.content }}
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
              class="px-3 py-1 text-xs border rounded-full border-woot-200 text-woot-700 hover:bg-woot-50"
              @click="send(starter)"
            >
              {{ starter }}
            </button>
          </div>
        </div>
        <form class="flex gap-2" @submit.prevent="send()">
          <textarea
            v-model="draftText"
            rows="2"
            class="flex-1 !mb-0 resize-none text-sm"
            :placeholder="t('PLACEHOLDER')"
            :disabled="!state.available"
            @keydown.enter.exact.prevent="send()"
          />
          <div class="flex flex-col gap-1">
            <woot-button
              size="small"
              :is-loading="sending"
              :disabled="!draftText.trim() || !state.available"
              @click="send()"
            >
              {{ t('SEND') }}
            </woot-button>
            <button
              type="button"
              class="text-[11px] text-slate-500 hover:underline"
              @click="reset"
            >
              {{ t('RESET') }}
            </button>
          </div>
        </form>
      </template>

      <template v-else>
        <input
          v-model="query"
          type="search"
          class="!mb-0 !h-9 !px-3 text-sm !border !border-solid !border-slate-200 !rounded-md !bg-white dark:!bg-slate-900 dark:!border-slate-600"
          :placeholder="t('SEARCH_METRIC')"
          data-test="add-indicator-search"
        />
        <div class="flex flex-col gap-2 overflow-y-auto max-h-[30rem]">
          <div v-for="group in catalog" :key="group.key">
            <p
              class="m-0 mb-1 text-[11px] font-semibold tracking-wide uppercase text-slate-500"
            >
              {{ $t(`CONTROL_BOARD.AREAS.${group.key}`) }}
            </p>
            <button
              v-for="m in group.list"
              :key="m.key"
              type="button"
              class="block w-full px-2 py-1.5 text-left rounded hover:bg-slate-50 dark:hover:bg-slate-700"
              :class="
                metric && metric.key === m.key
                  ? 'bg-woot-50 dark:bg-woot-900'
                  : ''
              "
              :data-test="`add-indicator-metric-${m.key}`"
              @click="startWith(m.key)"
            >
              <span class="block text-sm">{{ m.name }}</span>
              <span class="block text-[11px] text-slate-500 truncate">
                {{ m.about }}
              </span>
            </button>
          </div>
          <p v-if="!catalog.length" class="m-0 text-xs text-slate-500">
            {{ t('NO_METRIC_FOUND') }}
          </p>
        </div>
      </template>

      <div
        v-if="draft"
        class="flex flex-col gap-3 pt-3 border-t border-slate-100 dark:border-slate-700"
        data-test="add-indicator-draft"
      >
        <h3 class="m-0 text-xs font-semibold uppercase text-slate-500">
          {{ t('DRAFT_TITLE') }}
        </h3>
        <input
          :value="draft.title"
          type="text"
          class="!mb-0 font-semibold"
          @change="updateDraft({ title: $event.target.value })"
        />
        <select
          v-if="metric && metric.kind === 'flow'"
          :value="draft.spec.period || 'this_month'"
          class="!mb-0 text-sm"
          @change="setSpec('period', $event.target.value)"
        >
          <option v-for="p in periods" :key="p" :value="p">
            {{ $t(`CONTROL_BOARD.PERIODS.${p}`) }}
          </option>
        </select>
        <p v-if="preview.error" class="m-0 text-sm text-red-700">
          {{ preview.error }}
        </p>
        <div v-else class="p-3 rounded" :class="color.soft">
          <div class="flex items-baseline gap-2">
            <span class="w-2.5 h-2.5 rounded-full" :class="color.dot" />
            <span class="text-2xl font-bold">{{ fmt(result.value) }}</span>
          </div>
          <p class="m-0 text-xs" :class="color.text">
            {{ evaluation.reason || $t('CONTROL_BOARD.INFORMATIVE') }}
          </p>
          <TrendBars
            v-if="(result.series || []).length"
            class="mt-2"
            :series="result.series"
            :unit="metric ? metric.unit : 'count'"
            :currency="result.currency"
            :goal="evaluation.goal || null"
          />
          <p class="m-0 mt-2 text-[11px] text-slate-600">
            {{ (result.how || {}).formula }} · {{ (result.how || {}).source }}
          </p>
        </div>
        <label
          v-if="companionOptions.length"
          class="flex flex-col gap-1 text-xs"
        >
          {{ t('COMPANION') }}
          <select
            :value="companionKey"
            class="!mb-0 text-sm"
            @change="setCompanion($event.target.value)"
          >
            <option value="">{{ t('NO_COMPANION') }}</option>
            <option v-for="m in companionOptions" :key="m.key" :value="m.key">
              {{ m.name }}
            </option>
          </select>
        </label>
        <ControlEditor
          :value="draft.control"
          :metric="metric"
          @input="updateDraft({ control: $event })"
        />
        <div
          class="sticky bottom-0 flex flex-col gap-2 pt-2 bg-white border-t border-slate-100 dark:bg-slate-800 dark:border-slate-700"
        >
          <label class="flex flex-col gap-1 text-xs">
            {{ t('ADD_IN_SECTION') }}
            <select v-model="section" class="!mb-0 text-sm">
              <option value="">{{ sectionLabel(sectionKey) }}</option>
              <option
                v-for="s in sections.filter(x => x.key !== sectionKey)"
                :key="s.key"
                :value="s.key"
              >
                {{ s.name }}
              </option>
            </select>
          </label>
          <div class="flex gap-2">
            <woot-button
              class="flex-1"
              :is-loading="saving"
              data-test="add-indicator-add"
              @click="add"
            >
              {{ t('ADD_TO_THIS', { name: boardName }) }}
            </woot-button>
            <woot-button
              variant="clear"
              color-scheme="secondary"
              @click="updateDraft(null)"
            >
              {{ t('DISCARD') }}
            </woot-button>
          </div>
        </div>
      </div>
      <p v-else class="m-0 text-xs text-slate-500">{{ t('NO_DRAFT') }}</p>
    </div>
  </aside>
</template>
