<!--
  Plan-Constructor-CRM — «Construyendo tu Kontrolya…»: al presionar Construir, lo que se hizo (result.done) se va
  marcando bloque por bloque y al final «¡Listo!» con lo que no se pudo (result.skipped). Lo construido ya está hecho
  cuando esto se abre: el ritmo es para que se vea la obra.
-->
<script>
const STEP_MS = 450;

export default {
  name: 'BuildProgress',
  props: {
    result: { type: Object, required: true },
    name: { type: String, default: 'Dali' },
  },
  emits: ['close'],
  data() {
    return { shown: 0, timer: null };
  },
  computed: {
    lines() {
      return this.result.done || [];
    },
    skipped() {
      return this.result.skipped || [];
    },
    finished() {
      return this.shown >= this.lines.length;
    },
  },
  mounted() {
    this.timer = setInterval(() => {
      if (this.finished) {
        clearInterval(this.timer);
        return;
      }
      this.shown += 1;
    }, STEP_MS);
  },
  beforeDestroy() {
    clearInterval(this.timer);
  },
  methods: {
    t(key, params) {
      return this.$t(`CRM_BUILDER.PROGRESS.${key}`, params);
    },
  },
};
</script>

<template>
  <div
    class="fixed inset-0 z-50 flex items-center justify-center p-4 bg-slate-900/40"
  >
    <div
      class="w-full max-w-lg p-5 bg-white rounded-lg shadow-lg dark:bg-slate-800"
    >
      <h2 class="m-0 mb-3 text-lg font-semibold">
        {{ finished ? t('DONE_TITLE') : t('TITLE', { name }) }}
      </h2>
      <ul class="m-0 p-0 list-none max-h-80 overflow-y-auto">
        <li
          v-for="(line, i) in lines.slice(0, shown)"
          :key="i"
          class="flex items-start gap-2 py-1 text-sm text-slate-700 dark:text-slate-200"
        >
          <fluent-icon
            icon="checkmark-circle"
            size="16"
            class="flex-shrink-0 mt-0.5 text-green-600"
          />
          {{ line }}
        </li>
        <li
          v-if="!finished"
          class="flex items-center gap-2 py-1 text-sm text-slate-500"
        >
          <span class="w-3 h-3 rounded-full animate-pulse bg-woot-500" />
          {{ t('WORKING') }}
        </li>
      </ul>
      <template v-if="finished">
        <p
          v-for="line in skipped"
          :key="line"
          class="m-0 mt-2 text-xs text-amber-700"
        >
          {{ t('SKIPPED') }}: {{ line }}
        </p>
        <p class="mt-3 mb-4 text-sm text-slate-600 dark:text-slate-300">
          {{ t('DONE_TEXT') }}
        </p>
        <woot-button @click="$emit('close')">{{ t('NEXT') }}</woot-button>
      </template>
    </div>
  </div>
</template>
