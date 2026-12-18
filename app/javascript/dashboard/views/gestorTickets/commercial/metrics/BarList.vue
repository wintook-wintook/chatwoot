<!--
  Reparto en barras de un color con su cantidad al lado (2026-12-17): se lee de
  arriba abajo, de mayor a menor, sin leyenda ni colores que descifrar.
  rows: [{ label, count }] · sin renglones no se pinta nada.
-->
<script>
export default {
  name: 'BarList',
  props: {
    title: { type: String, required: true },
    rows: { type: Array, default: () => [] },
  },
  computed: {
    sorted() {
      return this.rows
        .filter(r => r.count > 0)
        .sort((a, b) => b.count - a.count);
    },
    total() {
      return this.sorted.reduce((sum, r) => sum + r.count, 0);
    },
  },
  methods: {
    width(row) {
      return `${Math.max(2, (row.count / this.sorted[0].count) * 100)}%`;
    },
    share(row) {
      return `${Math.round((row.count / this.total) * 100)}%`;
    },
  },
};
</script>

<template>
  <section
    v-if="sorted.length"
    class="p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
  >
    <h2
      class="m-0 mb-3 text-sm font-semibold text-slate-800 dark:text-slate-100"
    >
      {{ title }}
    </h2>
    <div class="flex flex-col gap-2">
      <div
        v-for="row in sorted"
        :key="row.label"
        class="grid items-center gap-3 grid-cols-[9rem_1fr_4.5rem]"
        :title="`${row.label}: ${row.count} (${share(row)})`"
      >
        <span class="text-sm truncate text-slate-600 dark:text-slate-300">
          {{ row.label }}
        </span>
        <div
          class="h-4 rounded-r bg-woot-500 dark:bg-woot-400"
          :style="{ width: width(row) }"
        />
        <span
          class="text-xs tabular-nums whitespace-nowrap text-slate-700 dark:text-slate-200"
        >
          <strong>{{ row.count }}</strong> · {{ share(row) }}
        </span>
      </div>
    </div>
  </section>
</template>
