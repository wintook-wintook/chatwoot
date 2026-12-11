<!--
  Dali · Constructor › Tableros — paso 1: «Tus tableros» (2026-12-11). Una tarjeta por tablero (clic = editarlo), el
  borrador sin guardar si hay uno y «+ Nuevo tablero», que pregunta cómo empezar: en blanco o con una plantilla. Abajo,
  plegado, «Lo que pediste y no hay».
-->
<script>
import { colorOf } from '../controlBoard/format';

export default {
  name: 'BoardsHome',
  props: {
    boards: { type: Array, default: () => [] },
    templates: { type: Array, default: () => [] },
    requests: { type: Array, default: () => [] },
    draft: { type: Object, default: null },
    chooser: { type: Boolean, default: false },
  },
  emits: ['open', 'draft', 'blank', 'template', 'request'],
  data() {
    return { choosing: this.chooser, showRequests: false };
  },
  methods: {
    t(key, params) {
      return this.$t(`CONTROL_BOARD.BUILDER.${key}`, params);
    },
    // El peor color de la última revisión de sus indicadores.
    dot(board) {
      const rank = { red: 3, yellow: 2, green: 1 };
      const worst = (board.indicators || [])
        .map(i => i.last_color)
        .filter(Boolean)
        .sort((a, b) => (rank[b] || 0) - (rank[a] || 0))[0];
      return colorOf(worst || 'gray').dot;
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-5 px-6 pb-8" data-test="boards-home">
    <section>
      <h2 class="m-0 mb-1 text-base font-semibold">{{ t('MY_BOARDS') }}</h2>
      <p class="m-0 mb-3 text-sm text-slate-500">{{ t('HOME_HINT') }}</p>
      <div class="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
        <button
          v-if="draft && draft.items.length"
          type="button"
          class="flex flex-col items-start gap-1 p-4 text-left border-2 border-dashed rounded-lg border-amber-300 bg-amber-50 hover:border-amber-400 dark:bg-slate-800"
          data-test="boards-home-draft"
          @click="$emit('draft')"
        >
          <span class="text-xs font-medium text-amber-800">
            {{ t('STATUS_DRAFT') }}
          </span>
          <span class="text-sm font-semibold">
            {{ draft.name || t('NEW_BOARD_DRAFT') }}
          </span>
          <span class="text-xs text-slate-600">
            {{ t('DRAFT_CONTINUE', { n: draft.items.length }) }}
          </span>
        </button>
        <button
          v-for="board in boards"
          :key="board.id"
          type="button"
          class="flex flex-col items-start gap-1 p-4 text-left bg-white border rounded-lg border-slate-100 hover:border-woot-300 dark:bg-slate-800 dark:border-slate-700"
          data-test="boards-home-board"
          @click="$emit('open', board.id)"
        >
          <span class="flex items-center gap-2 text-sm font-semibold">
            <span class="w-2.5 h-2.5 rounded-full" :class="dot(board)" />
            {{ board.name }}
          </span>
          <span class="text-xs text-slate-500">
            {{ t('BOARD_COUNT', { n: board.indicators_count }) }} ·
            {{ $t(`CONTROL_BOARD.SHARED.${board.shared}`) }}
          </span>
          <span class="mt-1 text-xs font-medium text-woot-600">
            {{ t('EDIT') }}
          </span>
        </button>
        <button
          type="button"
          class="flex flex-col items-center justify-center gap-1 p-4 border-2 border-dashed rounded-lg border-woot-200 text-woot-700 hover:bg-woot-50 dark:hover:bg-slate-800"
          data-test="boards-home-new"
          @click="choosing = !choosing"
        >
          <fluent-icon icon="add" size="20" />
          <span class="text-sm font-semibold">{{ t('NEW_BOARD') }}</span>
        </button>
      </div>
    </section>

    <section
      v-if="choosing"
      class="p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      data-test="boards-home-chooser"
    >
      <h3 class="m-0 mb-3 text-sm font-semibold">{{ t('HOW_TO_START') }}</h3>
      <div class="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
        <button
          type="button"
          class="flex flex-col items-start gap-1 p-3 text-left border rounded-lg border-slate-200 hover:border-woot-300 dark:border-slate-600"
          data-test="boards-home-blank"
          @click="$emit('blank')"
        >
          <span class="text-sm font-semibold">{{ t('START_BLANK') }}</span>
          <span class="text-xs text-slate-500">{{
            t('START_BLANK_HINT')
          }}</span>
        </button>
        <button
          v-for="template in templates"
          :key="template.key"
          type="button"
          class="flex flex-col items-start gap-1 p-3 text-left border rounded-lg border-slate-200 hover:border-woot-300 dark:border-slate-600"
          @click="$emit('template', template)"
        >
          <span class="text-sm font-semibold">{{ template.name }}</span>
          <span class="text-xs text-slate-500">{{ template.about }}</span>
          <span class="text-[11px] text-slate-400">
            {{
              $t('CONTROL_BOARD.TEMPLATE_COUNT', {
                n: template.indicators.length,
              })
            }}
          </span>
        </button>
      </div>
    </section>

    <section>
      <button
        type="button"
        class="flex items-center gap-1 text-sm font-medium text-slate-600 hover:text-woot-600 dark:text-slate-300"
        @click="showRequests = !showRequests"
      >
        <fluent-icon
          :icon="showRequests ? 'chevron-down' : 'chevron-right'"
          size="14"
        />
        {{ t('REQUESTS') }} ({{ requests.length }})
      </button>
      <div
        v-if="showRequests"
        class="p-3 mt-2 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      >
        <p class="m-0 mb-2 text-xs text-slate-500">{{ t('REQUESTS_HINT') }}</p>
        <p v-if="!requests.length" class="m-0 text-xs text-slate-500">
          {{ t('NO_REQUESTS') }}
        </p>
        <div
          v-for="request in requests"
          :key="request.id"
          class="flex items-start gap-2 py-2 border-t border-slate-50 dark:border-slate-700"
        >
          <span
            class="px-1.5 py-0.5 text-[10px] font-bold rounded bg-slate-100 text-slate-600"
            :title="t(`CASES.${request.case_kind}`)"
          >
            {{ request.case_kind }}
          </span>
          <div class="flex-1 min-w-0">
            <p class="m-0 text-sm">{{ request.question }}</p>
            <p v-if="request.missing" class="m-0 text-xs text-slate-500">
              {{ request.missing }}
            </p>
            <p class="m-0 text-[11px] text-slate-500">
              {{ t(`CASES.${request.case_kind}`) }}
            </p>
          </div>
          <button
            type="button"
            class="text-xs text-woot-600 hover:underline"
            @click="$emit('request', request, 'attended')"
          >
            {{ t('ATTENDED') }}
          </button>
          <button
            type="button"
            class="text-xs text-slate-500 hover:underline"
            @click="$emit('request', request, 'dismissed')"
          >
            {{ t('DISMISS') }}
          </button>
        </div>
      </div>
    </section>
  </div>
</template>
