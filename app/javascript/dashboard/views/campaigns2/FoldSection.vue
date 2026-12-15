<!-- Campaña con IA — un bloque que empieza cerrado: título, qué trae en una línea y su contenido al abrirlo. -->
<script>
export default {
  name: 'FoldSection',
  props: {
    title: { type: String, required: true },
    about: { type: String, default: '' },
    startOpen: { type: Boolean, default: false },
  },
  data() {
    return { open: this.startOpen };
  },
};
</script>

<template>
  <section class="border rounded-md border-slate-100 dark:border-slate-700">
    <button
      type="button"
      class="flex items-center justify-between w-full gap-2 p-3 text-left"
      :aria-expanded="open ? 'true' : 'false'"
      data-view-ok
      @click="open = !open"
    >
      <span>
        <span
          class="block text-sm font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ title }}
        </span>
        <span v-if="about" class="block text-xs text-slate-500">
          {{ about }}
        </span>
      </span>
      <fluent-icon
        :icon="open ? 'chevron-up' : 'chevron-down'"
        size="16"
        class="shrink-0 text-slate-500"
      />
    </button>
    <div v-if="open" class="flex flex-col gap-3 px-3 pb-3">
      <slot />
    </div>
  </section>
</template>
