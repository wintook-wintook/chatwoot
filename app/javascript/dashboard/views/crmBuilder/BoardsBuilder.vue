<!--
  Dali · Constructor › Tableros (Plan-Informes-BI BI1, solo el Administrador). 2026-12-11, en dos pasos para que nunca
  haya duda de qué se edita:
    1. «Tus tableros» (BoardsHome): una tarjeta por tablero, el borrador sin guardar y «+ Nuevo tablero» (en blanco o
       con una plantilla).
    2. Editando un tablero: a la izquierda «Agregar indicador» (AddIndicatorPanel: con Dali o escogiendo del
       catálogo; 2/5 del ancho, mínimo 26rem) y a la derecha el tablero como se verá (BoardEditor: «Lo principal»,
       secciones, arrastrar, menú de cada tarjeta; borrador o «Guardado»).
  Solapas en la orilla de cada panel: «›» abre la plática al 50 % y «‹» le regresa el espacio al diseño (40/60);
  se recuerda en el navegador. En el celular los dos paneles no caben: pestañas «Agregar | Diseño» (uno a la vez). ?board=<id> abre ese tablero; ?board=new abre «Tus tableros» con «Nuevo tablero» desplegado; ?pedir= (de Dali, el
  asistente) abre un borrador y se lo manda a Dali.
-->
<script>
import { useAlert } from 'dashboard/composables';
import ControlBoardsAPI from 'dashboard/api/controlBoards';
import BoardsHome from './BoardsHome.vue';
import BoardEditor, { draftKey, readDraft } from './BoardEditor.vue';
import AddIndicatorPanel from './AddIndicatorPanel.vue';

const SPLIT_KEY = 'kontrolya-board-split';
const SPLITS = {
  design: 'lg:grid-cols-[minmax(26rem,2fr)_minmax(0,3fr)]',
  chat: 'lg:grid-cols-[minmax(0,1fr)_minmax(0,1fr)]',
};

export default {
  name: 'BoardsBuilder',
  components: { BoardsHome, BoardEditor, AddIndicatorPanel },
  data() {
    return {
      state: null,
      view: 'home',
      target: null,
      draft: null,
      chooser: false,
      sections: [],
      saving: false,
      mobileTab: 'design',
      split:
        window.localStorage.getItem(SPLIT_KEY) === 'chat' ? 'chat' : 'design',
    };
  },
  computed: {
    accountId() {
      return this.$route.params.accountId;
    },
    boards() {
      return (this.state && this.state.boards) || [];
    },
    board() {
      return this.boards.find(b => b.id === this.target) || null;
    },
    splitClass() {
      return SPLITS[this.split];
    },
    editingName() {
      if (this.board) return this.board.name;
      return (this.draft && this.draft.name) || this.t('NEW_BOARD_DRAFT');
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`CONTROL_BOARD.BUILDER.${key}`, params);
    },
    errorText(error) {
      return (
        (error.response && error.response.data && error.response.data.error) ||
        this.$t('CONTROL_BOARD.ERROR')
      );
    },
    async load() {
      try {
        const { data } = await ControlBoardsAPI.builder();
        this.state = data;
        this.draft = readDraft(this.accountId);
        this.route(data);
      } catch (error) {
        useAlert(this.errorText(error));
      }
    },
    // Lo que pide la dirección: un tablero, «nuevo» o un pedido para Dali.
    route(data) {
      const { board, pedir } = this.$route.query;
      if (board === 'new') this.chooser = true;
      else if (this.boards.some(b => b.id === Number(board)))
        this.open(Number(board));
      if (pedir) {
        if (this.view !== 'edit') this.continueDraft(true);
        this.$nextTick(() => {
          const panel = this.$refs.panel;
          if (panel && data.available) panel.send(String(pedir));
          else if (panel) panel.draftText = String(pedir);
        });
      }
      if (board || pedir)
        this.$router.replace({ query: { tab: 'tableros' } }).catch(() => {});
    },
    async reload(boardId) {
      try {
        const { data } = await ControlBoardsAPI.builder();
        this.state = data;
        if (boardId) this.open(boardId);
      } catch (error) {
        useAlert(this.errorText(error));
      }
    },
    open(id) {
      this.target = id;
      this.view = 'edit';
    },
    goHome(removed) {
      this.view = 'home';
      this.target = null;
      this.chooser = false;
      this.draft = readDraft(this.accountId);
      if (removed) this.reload();
    },
    // El borrador: el que ya había o uno en blanco.
    continueDraft(keep = true) {
      const saved = keep ? readDraft(this.accountId) : null;
      this.draft = saved || { name: '', sections: [], items: [] };
      this.target = null;
      this.view = 'edit';
    },
    confirmReplace() {
      const saved = readDraft(this.accountId);
      if (!saved || !saved.items.length) return true;
      // eslint-disable-next-line no-alert
      return window.confirm(this.t('REPLACE_DRAFT_CONFIRM'));
    },
    startBlank() {
      if (!this.confirmReplace()) return;
      window.localStorage.removeItem(draftKey(this.accountId));
      this.continueDraft(false);
    },
    startTemplate(template) {
      if (!this.confirmReplace()) return;
      const draft = {
        name: template.name,
        template_key: template.key,
        area: template.area || null,
        sections: [],
        items: template.indicators.map(i => JSON.parse(JSON.stringify(i))),
      };
      window.localStorage.setItem(
        draftKey(this.accountId),
        JSON.stringify(draft)
      );
      this.draft = draft;
      this.target = null;
      this.view = 'edit';
    },
    saved(id) {
      this.draft = null;
      this.reload(id);
    },
    // El indicador en prueba va al tablero que se edita: al borrador o directo al que ya existe.
    async addIndicator({ section }) {
      const current = this.state.draft;
      if (!current) return;
      if (!this.board) {
        const { title, spec, control } = current;
        const item = { title, spec, control };
        if (current.companion_spec)
          item.companion_spec = current.companion_spec;
        this.$refs.editor.addItem(item, section);
        useAlert(this.t('ADDED_TO_DRAFT'));
        this.mobileTab = 'design';
        const { data } = await ControlBoardsAPI.builderDraft(null);
        this.state = data;
        return;
      }
      this.saving = true;
      try {
        const { data } = await ControlBoardsAPI.builderSave({
          dashboard_id: this.board.id,
          section,
        });
        useAlert(this.t('SAVED_TO', { name: data.saved_to.name }));
        this.mobileTab = 'design';
        this.state = data;
      } catch (error) {
        useAlert(this.errorText(error));
      } finally {
        this.saving = false;
      }
    },
    setSplit(split) {
      this.split = split;
      window.localStorage.setItem(SPLIT_KEY, split);
    },
    async markRequest(request, status) {
      await ControlBoardsAPI.updateRequest(request.id, status);
      this.state.requests = this.state.requests.filter(
        r => r.id !== request.id
      );
    },
  },
};
</script>

<template>
  <div v-if="state" class="flex flex-col flex-1 min-h-0">
    <BoardsHome
      v-if="view === 'home'"
      :boards="boards"
      :templates="state.templates || []"
      :requests="state.requests || []"
      :draft="draft"
      :chooser="chooser"
      @open="open"
      @draft="continueDraft(true)"
      @blank="startBlank"
      @template="startTemplate"
      @request="markRequest"
    />
    <button
      v-if="view !== 'home'"
      type="button"
      class="flex items-center self-start gap-1 px-6 mb-2 text-sm text-slate-600 hover:text-woot-600 dark:text-slate-300"
      data-test="board-editor-back"
      @click="goHome()"
    >
      <fluent-icon icon="chevron-left" size="16" />
      {{ t('MY_BOARDS') }}
    </button>
    <div
      v-if="view !== 'home'"
      class="flex gap-1 px-6 mb-2 lg:hidden"
      data-test="builder-mobile-tabs"
    >
      <button
        v-for="key in ['add', 'design']"
        :key="key"
        type="button"
        class="flex-1 px-2 py-1.5 text-sm rounded-md border"
        :class="
          mobileTab === key
            ? 'bg-woot-50 border-woot-300 text-woot-700 font-medium'
            : 'border-slate-200 text-slate-600 dark:text-slate-300'
        "
        @click="mobileTab = key"
      >
        {{ key === 'add' ? t('MOBILE_ADD') : t('MOBILE_DESIGN') }}
      </button>
    </div>
    <div
      v-if="view !== 'home'"
      class="grid flex-1 min-h-0 grid-cols-1 gap-4 px-6 pb-6"
      :class="splitClass"
    >
      <div
        class="relative flex-col min-w-0 min-h-0 lg:flex"
        :class="mobileTab === 'add' ? 'flex' : 'hidden'"
      >
        <button
          v-if="split === 'design'"
          type="button"
          class="absolute z-10 items-center justify-center hidden !p-0 w-6 h-14 -translate-y-1/2 bg-woot-50 border rounded-r-lg shadow-sm lg:flex top-1/2 -right-[1.4rem] border-woot-200 text-woot-700 hover:bg-woot-100 dark:bg-slate-800 dark:border-slate-700"
          :title="t('SPLIT_CHAT')"
          data-test="split-chat"
          @click="setSplit('chat')"
        >
          <fluent-icon icon="chevron-right" size="16" />
        </button>
        <AddIndicatorPanel
          ref="panel"
          class="flex-1"
          :state="state"
          :sections="sections"
          :board-name="editingName"
          :saving="saving"
          @state="state = $event"
          @add="addIndicator"
        />
      </div>
      <div
        class="relative flex-col min-w-0 min-h-0 lg:flex"
        :class="mobileTab === 'design' ? 'flex' : 'hidden'"
      >
        <button
          v-if="split === 'chat'"
          type="button"
          class="absolute z-10 items-center justify-center hidden !p-0 w-6 h-14 -translate-y-1/2 bg-woot-50 border rounded-l-lg shadow-sm lg:flex top-1/2 -left-[1.4rem] border-woot-200 text-woot-700 hover:bg-woot-100 dark:bg-slate-800 dark:border-slate-700"
          :title="t('SPLIT_DESIGN')"
          data-test="split-design"
          @click="setSplit('design')"
        >
          <fluent-icon icon="chevron-left" size="16" />
        </button>
        <BoardEditor
          ref="editor"
          :key="board ? `b${board.id}` : 'draft'"
          class="flex-1"
          :board="board"
          :draft="board ? null : draft"
          :metrics="state.metrics || []"
          @back="goHome"
          @reload="reload()"
          @saved="saved"
          @sections="sections = $event"
        />
      </div>
    </div>
  </div>
</template>
