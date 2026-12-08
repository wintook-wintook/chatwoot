<!--
  Plan-Agenda-Citas — buscador de servicios del catálogo para el tipo de cita, con la misma mecánica que «Agregar
  contacto» de la organización: escribe, elige de la lista y queda agregado. Solo servicios (no productos ni refacciones);
  no ofrece los que ya están en el tipo (exclude).
-->
<script>
import CatalogItemsAPI from 'dashboard/api/catalogItems';

export default {
  name: 'ServicePicker',
  props: {
    exclude: { type: Array, default: () => [] },
    placeholder: { type: String, default: '' },
    emptyText: { type: String, default: '' },
  },
  emits: ['pick'],
  data() {
    return { query: '', results: [], isSearching: false, timer: null };
  },
  computed: {
    shownResults() {
      return this.results.filter(item => !this.exclude.includes(item.id));
    },
    open() {
      return (
        this.shownResults.length ||
        (this.query.trim().length >= 2 && !this.isSearching)
      );
    },
  },
  beforeDestroy() {
    clearTimeout(this.timer);
  },
  methods: {
    minutesText(n) {
      return `${n} min`;
    },
    onInput() {
      clearTimeout(this.timer);
      this.timer = setTimeout(this.search, 300);
    },
    async search() {
      const q = this.query.trim();
      if (q.length < 2) {
        this.results = [];
        return;
      }
      this.isSearching = true;
      try {
        const { data } = await CatalogItemsAPI.search({ q, kind: 'service' });
        this.results = (data.catalog_items || []).slice(0, 8);
      } catch (_e) {
        this.results = [];
      } finally {
        this.isSearching = false;
      }
    },
    pick(item) {
      this.$emit('pick', item);
      this.query = '';
      this.results = [];
    },
    // Deja que el clic en la lista llegue antes de cerrarla.
    onBlur() {
      setTimeout(() => {
        this.results = [];
      }, 150);
    },
  },
};
</script>

<template>
  <div class="relative">
    <input
      v-model="query"
      type="text"
      class="input !mb-0"
      :placeholder="placeholder"
      @input="onInput"
      @blur="onBlur"
    />
    <ul
      v-if="open"
      class="absolute left-0 right-0 z-50 py-1 mt-1 overflow-y-auto list-none bg-white border rounded-md shadow-md top-full dark:bg-slate-800 border-slate-100 dark:border-slate-700 max-h-60"
    >
      <li
        v-for="item in shownResults"
        :key="item.id"
        class="flex justify-between gap-2 px-3 py-2 text-sm cursor-pointer hover:bg-slate-50 dark:hover:bg-slate-700"
        @mousedown.prevent="pick(item)"
      >
        <span class="text-slate-800 dark:text-slate-100">{{ item.name }}</span>
        <span v-if="item.duration_minutes" class="text-xs text-slate-500">
          {{ minutesText(item.duration_minutes) }}
        </span>
      </li>
      <li
        v-if="!shownResults.length"
        class="px-3 py-2 text-sm text-slate-400 dark:text-slate-500"
      >
        {{ emptyText }}
      </li>
    </ul>
  </div>
</template>
