<!--
  Dali · Constructor › Tableros — paso 2: editando UN tablero (2026-12-11). Arriba, siempre claro qué se edita:
  «← Tus tableros», el nombre, quién lo ve y el estado (🟢 «Guardado»: un tablero que ya existe, cada cambio se guarda
  al momento · 🟡 «Borrador»: uno nuevo que se crea hasta «Guardar tablero»; vive en el navegador). Al centro el
  tablero como se verá: «Lo principal» (los fijados) y las secciones; se arrastran tarjetas y secciones (vuedraggable)
  y cada tarjeta tiene su menú (meta, tamaño, mover a sección, fijar, quitar). Si el tablero no tiene secciones
  propias se arranca con una por área; al primer cambio se guardan como suyas (PATCH /control_boards/:id/layout).
  Agregar indicadores es en el panel de la izquierda (AddIndicatorPanel); este componente recibe addItem().
-->
<script>
import draggable from 'vuedraggable';
import { useAlert } from 'dashboard/composables';
import ControlBoardsAPI from 'dashboard/api/controlBoards';
import ControlEditor from '../controlBoard/ControlEditor.vue';
import { colorOf } from '../controlBoard/format';

const SIZES = ['small', 'medium', 'large'];
const clone = value => JSON.parse(JSON.stringify(value));

export const draftKey = accountId => `kontrolya-board-draft-${accountId}`;

export const readDraft = accountId => {
  try {
    const saved = JSON.parse(
      window.localStorage.getItem(draftKey(accountId)) || 'null'
    );
    if (saved && Array.isArray(saved.items)) return saved;
  } catch (e) {
    // borrador dañado: se empieza en blanco
  }
  return null;
};

export default {
  name: 'BoardEditor',
  components: { Draggable: draggable, ControlEditor },
  props: {
    // Un tablero que ya existe (de state.boards, con indicators) o null para el borrador.
    board: { type: Object, default: null },
    draft: { type: Object, default: null },
    metrics: { type: Array, default: () => [] },
  },
  emits: ['back', 'reload', 'saved', 'sections'],
  data() {
    return {
      name: '',
      principal: [],
      groups: [],
      busy: false,
      menu: null,
      editing: null,
      control: null,
      suggested: null,
      newSection: null,
      renaming: null,
    };
  },
  computed: {
    isDraft() {
      return !this.board;
    },
    accountId() {
      return this.$route.params.accountId;
    },
    sizes() {
      return SIZES;
    },
    total() {
      return (
        this.principal.length +
        this.groups.reduce((sum, g) => sum + g.items.length, 0)
      );
    },
    boardsPath() {
      const query = this.board ? `?board=${this.board.id}` : '';
      return `/app/accounts/${this.accountId}/control-boards${query}`;
    },
  },
  watch: {
    board: {
      immediate: true,
      handler() {
        if (!this.isDraft) this.build(this.board);
      },
    },
    draft: {
      immediate: true,
      handler(value) {
        if (this.isDraft && value) this.build(value);
      },
    },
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
    color(item) {
      return colorOf(item.last_color || 'gray');
    },
    metricOf(item) {
      const key = (item.spec || {}).metric;
      return this.metrics.find(m => m.key === key) || item.metric || null;
    },
    areaOf(item) {
      const metric = this.metricOf(item);
      return (metric && metric.group) || 'sales';
    },
    areaName(area) {
      return this.$t(`CONTROL_BOARD.AREAS.${area}`);
    },
    summary(item) {
      const c = item.control;
      if (!c) return this.$t('CONTROL_BOARD.CONTROL.MODES.none');
      const label = this.$t(`CONTROL_BOARD.CONTROL.MODES.${c.mode}`);
      const goal = c.goal || {};
      if (c.mode !== 'goal') return label;
      if (goal.source === 'fixed' && goal.value !== undefined)
        return `${label}: ${goal.value}`;
      return `${label} (${this.$t(
        `CONTROL_BOARD.CONTROL.SOURCES.${goal.source || 'fixed'}`
      )})`;
    },
    // Las listas que se arrastran: «Lo principal» y una por sección (las suyas o, si no tiene, una por área).
    build(source) {
      const items = clone(source.indicators || source.items || []).map(i => ({
        ...i,
        size: i.size || 'medium',
      }));
      this.name = source.name || '';
      let sections = clone(source.sections || []);
      if (!sections.length) {
        const areas = [];
        items
          .filter(item => !item.pinned)
          .forEach(item => {
            const area = this.areaOf(item);
            if (!areas.includes(area)) areas.push(area);
          });
        sections = areas.map(area => ({
          key: `area-${area}`,
          name: this.areaName(area),
        }));
        items.forEach(item => {
          if (!item.section) item.section = `area-${this.areaOf(item)}`;
        });
      }
      const keys = sections.map(s => s.key);
      const orphans = items.filter(i => !i.pinned && !keys.includes(i.section));
      if (orphans.length) {
        sections.push({ key: 'otros', name: this.t('OTHER_SECTION') });
        orphans.forEach(item => {
          item.section = 'otros';
        });
      }
      this.principal = items.filter(i => i.pinned);
      this.groups = sections.map(s => ({
        ...s,
        items: items.filter(i => !i.pinned && i.section === s.key),
      }));
      this.announceSections();
    },
    announceSections() {
      this.$emit(
        'sections',
        this.groups.map(g => ({ key: g.key, name: g.name }))
      );
    },
    // Lo que se guarda: el orden de arriba abajo, con la sección y si va en «Lo principal».
    flat() {
      const pinned = this.principal.map(i => ({ ...i, pinned: true }));
      const rest = this.groups.flatMap(g =>
        g.items.map(i => ({ ...i, pinned: false, section: g.key }))
      );
      return [...pinned, ...rest];
    },
    sectionsOut() {
      return this.groups.map(g => ({ key: g.key, name: g.name }));
    },
    // Después de cada cambio: el borrador se guarda en el navegador; el tablero, en el servidor.
    async changed() {
      // Una sección automática (por área) que se quedó sin tarjetas se quita sola; las que creó el usuario se quedan.
      this.groups = this.groups.filter(
        g => g.items.length || !g.key.startsWith('area-')
      );
      this.announceSections();
      if (this.isDraft) {
        this.storeDraft();
        return;
      }
      const items = this.flat().map(i => ({
        id: i.id,
        section: i.section,
        pinned: i.pinned,
        size: i.size,
      }));
      await this.run(() =>
        ControlBoardsAPI.layout(this.board.id, {
          sections: this.sectionsOut(),
          items,
        })
      );
    },
    storeDraft() {
      const draft = {
        ...(this.draft || {}),
        name: this.name,
        sections: this.sectionsOut(),
        items: this.flat(),
      };
      try {
        window.localStorage.setItem(
          draftKey(this.accountId),
          JSON.stringify(draft)
        );
      } catch (e) {
        // sin almacenamiento local el borrador vive mientras la pantalla está abierta
      }
    },
    async run(action, reload = true) {
      this.busy = true;
      try {
        await action();
        if (reload) this.$emit('reload');
        return true;
      } catch (error) {
        useAlert(this.errorText(error));
        this.$emit('reload');
        return false;
      } finally {
        this.busy = false;
      }
    },
    // ── Lo llama BoardsBuilder con el indicador en prueba (solo en el borrador) ──
    addItem(item, sectionKey) {
      const group = this.ensureSection(sectionKey, item);
      group.items.push({ ...clone(item), size: 'medium', pinned: false });
      this.changed();
    },
    ensureSection(sectionKey, item) {
      let group = this.groups.find(g => g.key === sectionKey);
      if (!group) {
        const area = this.areaOf(item);
        group = this.groups.find(g => g.key === `area-${area}`);
        if (!group) {
          group = { key: `area-${area}`, name: this.areaName(area), items: [] };
          this.groups.push(group);
        }
      }
      return group;
    },
    // ── Nombre, quién lo ve, guardar y borrar ──
    rename() {
      const name = this.name.trim();
      if (this.isDraft) {
        this.storeDraft();
        return;
      }
      if (!name || name === this.board.name) return;
      this.run(() => ControlBoardsAPI.updateBoard(this.board.id, { name }));
    },
    share(event) {
      this.run(() =>
        ControlBoardsAPI.updateBoard(this.board.id, {
          shared: event.target.value,
        })
      );
    },
    async saveDraft() {
      if (!this.total) return;
      this.busy = true;
      try {
        const { data } = await ControlBoardsAPI.createBoard({
          name: this.name.trim() || this.t('DEFAULT_NAME'),
          template_key: this.draft && this.draft.template_key,
          area: this.draft && this.draft.area,
          sections: this.sectionsOut(),
          indicators: this.flat().map(i => ({
            title: i.title,
            spec: i.spec,
            control: i.control,
            companion_spec: i.companion_spec,
            pinned: i.pinned,
            section: i.section,
            size: i.size,
          })),
        });
        window.localStorage.removeItem(draftKey(this.accountId));
        useAlert(this.$t('CONTROL_BOARD.CREATED', { name: data.name }));
        this.$emit('saved', data.id);
      } catch (error) {
        useAlert(this.errorText(error));
      } finally {
        this.busy = false;
      }
    },
    discardDraft() {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t('DISCARD_DRAFT_CONFIRM'))) return;
      window.localStorage.removeItem(draftKey(this.accountId));
      this.$emit('back');
    },
    async removeBoard() {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.$t('CONTROL_BOARD.REMOVE_BOARD_CONFIRM')))
        return;
      const ok = await this.run(
        () => ControlBoardsAPI.removeBoard(this.board.id),
        false
      );
      if (ok) this.$emit('back', true);
    },
    // ── Secciones ──
    startSection() {
      this.newSection = '';
      this.$nextTick(() => {
        if (this.$refs.newSection) this.$refs.newSection.focus();
      });
    },
    addSection() {
      const name = (this.newSection || '').trim();
      this.newSection = null;
      if (!name) return;
      this.groups.push({
        key: `s${Date.now().toString(36)}`,
        name,
        items: [],
      });
      this.changed();
    },
    renameSection(group, value) {
      this.renaming = null;
      const name = value.trim();
      if (!name || name === group.name) return;
      group.name = name;
      this.changed();
    },
    removeSection(group) {
      if (group.items.length) {
        const other = this.groups.find(g => g !== group);
        if (!other) {
          useAlert(this.t('SECTION_NOT_EMPTY'));
          return;
        }
        other.items.push(...group.items);
      }
      this.groups = this.groups.filter(g => g !== group);
      this.changed();
    },
    // ── Cada tarjeta ──
    listOf(item) {
      if (this.principal.includes(item)) return this.principal;
      const group = this.groups.find(g => g.items.includes(item));
      return group ? group.items : [];
    },
    openMenu(item) {
      this.menu = this.menu === item ? null : item;
    },
    setSize(item, size) {
      this.menu = null;
      item.size = size;
      this.changed();
    },
    moveTo(item, group) {
      this.menu = null;
      const list = this.listOf(item);
      list.splice(list.indexOf(item), 1);
      group.items.push(item);
      this.changed();
    },
    togglePin(item) {
      this.menu = null;
      const list = this.listOf(item);
      list.splice(list.indexOf(item), 1);
      if (list === this.principal) {
        this.ensureSection(item.section, item).items.unshift(item);
      } else {
        this.principal.push(item);
      }
      this.changed();
    },
    async removeItem(item) {
      this.menu = null;
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.$t('CONTROL_BOARD.REMOVE_CONFIRM'))) return;
      const list = this.listOf(item);
      list.splice(list.indexOf(item), 1);
      if (this.isDraft) {
        this.changed();
        return;
      }
      await this.run(() => ControlBoardsAPI.removeIndicator(item.id));
    },
    async editGoal(item) {
      this.menu = null;
      this.editing = item;
      this.control = item.control ? clone(item.control) : null;
      this.suggested = null;
      try {
        const { data } = await ControlBoardsAPI.suggestGoal(item.spec);
        this.suggested = data.value;
      } catch (e) {
        this.suggested = null;
      }
    },
    async saveGoal() {
      const item = this.editing;
      item.control = this.control;
      this.editing = null;
      if (this.isDraft) {
        this.changed();
        return;
      }
      await this.run(() =>
        ControlBoardsAPI.updateIndicator(item.id, { control: this.control })
      );
    },
    setTitle(item, title) {
      if (!title.trim() || title === item.title) return;
      item.title = title.trim();
      if (this.isDraft) {
        this.changed();
        return;
      }
      this.run(() => ControlBoardsAPI.updateIndicator(item.id, { title }));
    },
    span(item) {
      // En el editor (más angosto) la grande ocupa las dos columnas; la chica se ve más baja.
      return item.size === 'large' ? 'sm:col-span-2' : '';
    },
  },
};
</script>

<template>
  <section class="flex flex-col min-h-0 gap-3" data-test="board-editor">
    <header
      class="flex flex-wrap items-center gap-2 p-3 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
    >
      <input
        v-model="name"
        type="text"
        class="!mb-0 flex-1 min-w-[10rem] !h-9 font-semibold"
        :placeholder="t('NEW_BOARD_NAME')"
        data-test="board-editor-name"
        @change="rename"
      />
      <select
        v-if="board"
        class="!mb-0 !w-auto !h-9 !py-0 text-sm"
        :value="board.shared"
        :title="$t('CONTROL_BOARD.SHARE')"
        @change="share"
      >
        <option value="all">{{ $t('CONTROL_BOARD.SHARED.all') }}</option>
        <option value="private">
          {{ $t('CONTROL_BOARD.SHARED.private') }}
        </option>
      </select>
      <span
        class="px-2 py-1 text-xs font-medium rounded-full"
        :class="
          isDraft
            ? 'bg-amber-50 text-amber-800 dark:bg-amber-900 dark:text-amber-100'
            : 'bg-green-50 text-green-800 dark:bg-green-900 dark:text-green-100'
        "
        data-test="board-editor-status"
      >
        {{ isDraft ? t('STATUS_DRAFT') : t('STATUS_SAVED') }}
      </span>
      <template v-if="isDraft">
        <woot-button
          size="small"
          :is-loading="busy"
          :disabled="!total"
          data-test="board-editor-save"
          @click="saveDraft"
        >
          {{ t('SAVE_BOARD') }}
        </woot-button>
        <woot-button
          size="small"
          variant="clear"
          color-scheme="secondary"
          @click="discardDraft"
        >
          {{ t('DISCARD_DRAFT') }}
        </woot-button>
      </template>
      <template v-else>
        <router-link
          :to="boardsPath"
          class="text-xs text-woot-600 hover:underline"
        >
          {{ t('SEE_IN_REPORTS') }}
        </router-link>
        <button
          type="button"
          class="p-1 rounded text-slate-500 hover:bg-red-50 hover:text-red-600"
          :title="$t('CONTROL_BOARD.REMOVE_BOARD')"
          @click="removeBoard"
        >
          <fluent-icon icon="delete" size="18" />
        </button>
      </template>
    </header>

    <p v-if="isDraft" class="m-0 text-xs text-amber-700 dark:text-amber-300">
      {{ t('DRAFT_HINT') }}
    </p>

    <div class="flex flex-col gap-4 pb-6 overflow-x-hidden overflow-y-auto">
      <section
        class="p-3 border border-dashed rounded-lg border-amber-200 bg-amber-50/40 dark:bg-slate-800"
      >
        <h3
          class="flex items-center gap-1 m-0 mb-2 text-xs font-semibold tracking-wide uppercase text-amber-800 dark:text-amber-200"
        >
          <fluent-icon icon="star-emphasis" size="14" />
          {{ $t('CONTROL_BOARD.PRINCIPAL') }}
        </h3>
        <Draggable
          v-model="principal"
          group="cards"
          handle=".drag-card"
          class="grid grid-cols-1 gap-2 min-h-[3rem] sm:grid-cols-2"
          @end="changed"
        >
          <article
            v-for="item in principal"
            :key="item.id || `p-${item.spec.metric}-${item.title}`"
            class="relative flex items-center gap-2 p-2 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
          >
            <span class="cursor-move drag-card text-slate-400">
              <fluent-icon icon="drag" size="16" />
            </span>
            <span
              class="w-2.5 h-2.5 rounded-full shrink-0"
              :class="color(item).dot"
            />
            <span class="flex-1 text-sm font-semibold truncate">
              {{ item.title }}
            </span>
            <button
              type="button"
              class="p-1 rounded text-slate-500 hover:bg-slate-100"
              @click="openMenu(item)"
            >
              <fluent-icon icon="more-vertical" size="16" />
            </button>
            <div
              v-if="menu === item"
              class="absolute right-0 z-20 w-56 p-1 bg-white border rounded-lg shadow-lg top-10 border-slate-100 dark:bg-slate-800 dark:border-slate-700"
            >
              <button type="button" class="menu-item" @click="editGoal(item)">
                {{ t('MENU.GOAL') }}
              </button>
              <button type="button" class="menu-item" @click="togglePin(item)">
                {{ t('MENU.UNPIN') }}
              </button>
              <button
                type="button"
                class="text-red-600 menu-item"
                @click="removeItem(item)"
              >
                {{ t('MENU.REMOVE') }}
              </button>
            </div>
          </article>
        </Draggable>
        <p
          v-if="!principal.length"
          class="m-0 text-xs text-amber-700 dark:text-amber-300"
        >
          {{ t('PRINCIPAL_EMPTY') }}
        </p>
      </section>

      <Draggable
        v-model="groups"
        handle=".drag-section"
        class="flex flex-col gap-4"
        @end="changed"
      >
        <section
          v-for="group in groups"
          :key="group.key"
          class="p-3 border rounded-lg border-slate-100 bg-slate-25 dark:bg-slate-900 dark:border-slate-700"
          data-test="board-editor-section"
        >
          <header class="flex items-center gap-2 mb-2">
            <span
              class="cursor-move drag-section text-slate-400"
              :title="t('DRAG_SECTION')"
            >
              <fluent-icon icon="drag" size="16" />
            </span>
            <input
              v-if="renaming === group.key"
              :value="group.name"
              type="text"
              class="!mb-0 !h-8 text-sm flex-1"
              @change="renameSection(group, $event.target.value)"
              @blur="renameSection(group, $event.target.value)"
            />
            <h3
              v-else
              class="flex-1 m-0 text-sm font-semibold cursor-text text-slate-700 dark:text-slate-200"
              :title="t('RENAME_SECTION')"
              @click="renaming = group.key"
            >
              {{ group.name }}
              <span class="text-xs font-normal text-slate-400">
                ({{ group.items.length }})
              </span>
            </h3>
            <button
              type="button"
              class="p-1 rounded text-slate-400 hover:bg-red-50 hover:text-red-600"
              :title="t('REMOVE_SECTION')"
              @click="removeSection(group)"
            >
              <fluent-icon icon="dismiss" size="14" />
            </button>
          </header>
          <Draggable
            v-model="group.items"
            group="cards"
            handle=".drag-card"
            class="grid grid-cols-1 gap-2 min-h-[3.5rem] grid-flow-dense sm:grid-cols-2"
            @end="changed"
          >
            <article
              v-for="item in group.items"
              :key="item.id || `${group.key}-${item.spec.metric}-${item.title}`"
              class="relative flex flex-col gap-1 p-2 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
              :class="span(item)"
              data-test="board-editor-card"
            >
              <div class="flex items-center gap-2">
                <span class="cursor-move drag-card text-slate-400">
                  <fluent-icon icon="drag" size="16" />
                </span>
                <span
                  class="w-2.5 h-2.5 rounded-full shrink-0"
                  :class="color(item).dot"
                />
                <input
                  :value="item.title"
                  type="text"
                  class="!mb-0 !h-7 !py-0 !px-1 flex-1 min-w-0 text-sm font-semibold !border-transparent hover:!border-slate-200"
                  @change="setTitle(item, $event.target.value)"
                />
                <button
                  type="button"
                  class="p-1 rounded text-slate-500 hover:bg-slate-100"
                  data-test="board-editor-card-menu"
                  @click="openMenu(item)"
                >
                  <fluent-icon icon="more-vertical" size="16" />
                </button>
              </div>
              <p class="m-0 pl-6 text-[11px] text-slate-500 truncate">
                {{ metricOf(item) ? metricOf(item).name : item.spec.metric }}
                · {{ summary(item) }}
              </p>
              <p class="m-0 pl-6 text-[11px] text-slate-400">
                {{ t(`SIZES.${item.size || 'medium'}`) }}
              </p>
              <div
                v-if="menu === item"
                class="absolute right-0 z-20 w-56 p-1 bg-white border rounded-lg shadow-lg top-10 border-slate-100 dark:bg-slate-800 dark:border-slate-700"
              >
                <button type="button" class="menu-item" @click="editGoal(item)">
                  {{ t('MENU.GOAL') }}
                </button>
                <button
                  type="button"
                  class="menu-item"
                  @click="togglePin(item)"
                >
                  {{ t('MENU.PIN') }}
                </button>
                <p class="px-3 pt-2 m-0 text-[11px] text-slate-500">
                  {{ t('MENU.SIZE') }}
                </p>
                <div class="flex gap-1 px-2 pb-1">
                  <button
                    v-for="size in sizes"
                    :key="size"
                    type="button"
                    class="flex-1 px-1 py-1 text-xs border rounded"
                    :class="
                      item.size === size
                        ? 'border-woot-500 bg-woot-50 text-woot-700'
                        : 'border-slate-200'
                    "
                    @click="setSize(item, size)"
                  >
                    {{ t(`SIZES.${size}`) }}
                  </button>
                </div>
                <template v-if="groups.length > 1">
                  <p class="px-3 pt-2 m-0 text-[11px] text-slate-500">
                    {{ t('MENU.MOVE_TO') }}
                  </p>
                  <button
                    v-for="other in groups.filter(g => g !== group)"
                    :key="other.key"
                    type="button"
                    class="menu-item"
                    @click="moveTo(item, other)"
                  >
                    {{ other.name }}
                  </button>
                </template>
                <button
                  type="button"
                  class="text-red-600 menu-item"
                  @click="removeItem(item)"
                >
                  {{ t('MENU.REMOVE') }}
                </button>
              </div>
            </article>
          </Draggable>
          <p v-if="!group.items.length" class="m-0 text-xs text-slate-400">
            {{ t('SECTION_EMPTY') }}
          </p>
        </section>
      </Draggable>

      <div class="flex items-center gap-2">
        <template v-if="newSection !== null">
          <input
            ref="newSection"
            v-model="newSection"
            type="text"
            class="!mb-0 !h-9 flex-1"
            :placeholder="t('SECTION_NAME')"
            @keydown.enter.prevent="addSection"
          />
          <woot-button size="small" @click="addSection">
            {{ t('ADD_SECTION_OK') }}
          </woot-button>
          <woot-button size="small" variant="clear" @click="newSection = null">
            {{ $t('CONTROL_BOARD.CANCEL') }}
          </woot-button>
        </template>
        <woot-button
          v-else
          size="small"
          variant="smooth"
          icon="add"
          data-test="board-editor-add-section"
          @click="startSection"
        >
          {{ t('ADD_SECTION') }}
        </woot-button>
        <span v-if="!total" class="text-xs text-slate-500">
          {{ t('EMPTY_BOARD') }}
        </span>
      </div>
    </div>

    <div
      v-if="editing"
      class="fixed inset-0 z-50 flex items-center justify-center p-4 backdrop"
      @click.self="editing = null"
    >
      <div
        class="flex flex-col w-full max-w-lg gap-3 p-4 overflow-y-auto bg-white rounded-lg shadow-xl max-h-[90vh] dark:bg-slate-800"
      >
        <h3 class="m-0 text-base font-semibold">
          {{ t('GOAL_OF', { name: editing.title }) }}
        </h3>
        <ControlEditor
          v-model="control"
          :metric="metricOf(editing)"
          :suggested="suggested"
        />
        <div class="flex justify-end gap-2">
          <woot-button size="small" variant="clear" @click="editing = null">
            {{ $t('CONTROL_BOARD.CANCEL') }}
          </woot-button>
          <woot-button size="small" :is-loading="busy" @click="saveGoal">
            {{ $t('CONTROL_BOARD.SAVE') }}
          </woot-button>
        </div>
      </div>
    </div>
  </section>
</template>

<style scoped>
.backdrop {
  background: rgba(15, 23, 42, 0.4);
}

.menu-item {
  @apply block w-full px-3 py-1.5 text-sm text-left rounded hover:bg-slate-50 dark:hover:bg-slate-700;
}
</style>
