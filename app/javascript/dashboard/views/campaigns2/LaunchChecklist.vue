<!--
  Campaña con IA — la revisión en «Cuándo y lanzar»: primero lo que no deja lanzar (rojo), luego lo que conviene ver
  (amarillo), cada uno con «Corregir» que lleva a su paso; lo que está bien, junto y cerrado.
  stepOf(key) → el paso donde se corrige, o '' si no es de un paso (la integración de IA, el dominio…).
-->
<script>
export default {
  name: 'LaunchChecklist',
  props: {
    items: { type: Array, default: () => [] },
    stepOf: { type: Function, required: true },
    stepNames: { type: Object, default: () => ({}) },
    viewOnly: { type: Boolean, default: false },
  },
  emits: ['go'],
  data() {
    return { showOk: false };
  },
  computed: {
    errors() {
      return this.items.filter(i => i.level === 'error');
    },
    warnings() {
      return this.items.filter(i => i.level === 'warning');
    },
    oks() {
      return this.items.filter(i => i.level === 'ok');
    },
    title() {
      if (this.errors.length)
        return this.t('MISSING', { n: this.errors.length });
      return this.t('READY');
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CAMPAIGNS2.CHECKLIST.${key}`, params);
    },
  },
};
</script>

<template>
  <section
    v-show="items.length"
    class="flex flex-col gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-700"
    data-test="checklist"
  >
    <p
      class="m-0 text-sm font-semibold"
      :class="errors.length ? 'text-red-600' : 'text-green-700'"
    >
      {{ title }}
    </p>
    <ul class="flex flex-col gap-2 m-0 list-none">
      <li
        v-for="item in [...errors, ...warnings]"
        :key="item.key"
        class="flex items-start gap-2 text-sm"
        :class="
          item.level === 'error'
            ? 'text-red-600'
            : 'text-amber-700 dark:text-amber-400'
        "
      >
        <fluent-icon
          :icon="item.level === 'error' ? 'dismiss-circle' : 'warning'"
          size="16"
          class="mt-0.5 shrink-0"
        />
        <span>
          {{ item.text }}
          <button
            v-if="stepOf(item.key) && !viewOnly"
            type="button"
            class="font-medium text-woot-600 hover:underline"
            :data-test="`fix-${item.key}`"
            @click="$emit('go', stepOf(item.key), item.key)"
          >
            {{ t('FIX', { step: stepNames[stepOf(item.key)] }) }}
          </button>
        </span>
      </li>
    </ul>
    <button
      v-if="oks.length"
      type="button"
      class="flex items-center self-start gap-1 text-xs text-green-700 dark:text-green-400 hover:underline"
      data-view-ok
      @click="showOk = !showOk"
    >
      <fluent-icon icon="checkmark-circle" size="14" />
      {{ t(showOk ? 'HIDE_OK' : 'SHOW_OK', { n: oks.length }) }}
    </button>
    <ul v-if="showOk" class="flex flex-col gap-1 pl-5 m-0 text-xs list-disc">
      <li v-for="item in oks" :key="item.key">{{ item.text }}</li>
    </ul>
  </section>
</template>
