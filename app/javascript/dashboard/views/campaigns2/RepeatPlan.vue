<!--
  Campaña con IA · Comunicar — debajo del primer mensaje y sus repeticiones: agregar otra (hasta MAX) y a quién le llegan
  (solo a quien no lo ha visto, o a todos). La fecha de cada una va en su tarjeta (RepeatDate).
-->
<script>
const MAX = 4;

export default {
  name: 'RepeatPlan',
  props: {
    count: { type: Number, default: 0 },
    // unseen | all
    to: { type: String, default: 'unseen' },
    isEmail: { type: Boolean, default: false },
  },
  emits: ['add', 'update:to'],
  data() {
    return { max: MAX, choices: ['unseen', 'all'] };
  },
  methods: {
    t(key) {
      return this.$t(`CAMPAIGNS2.COMMUNICATE_FLOW.REPEATS.${key}`);
    },
    about(who) {
      return who === 'unseen' && this.isEmail
        ? this.t('unseen_EMAIL')
        : this.t(`${who}_ABOUT`);
    },
  },
};
</script>

<template>
  <section
    class="flex flex-col gap-2 p-3 border border-dashed rounded-md border-slate-200 dark:border-slate-600"
    data-test="communicate-repeats"
  >
    <p class="m-0 text-sm font-semibold">{{ t('TITLE') }}</p>
    <p class="m-0 text-xs text-slate-500">{{ t('HINT') }}</p>
    <button
      v-if="count < max"
      type="button"
      class="self-start text-sm text-woot-600 hover:underline"
      data-test="repeat-add"
      @click="$emit('add')"
    >
      {{ t('ADD') }}
    </button>
    <fieldset v-if="count" class="flex flex-col gap-1" data-test="repeat-to">
      <legend class="!mb-1 text-sm font-medium">{{ t('TO') }}</legend>
      <label
        v-for="who in choices"
        :key="who"
        class="flex items-start gap-2 mb-0 text-sm"
      >
        <input
          type="radio"
          class="!m-0 mt-1"
          :checked="to === who"
          @change="$emit('update:to', who)"
        />
        <span>
          {{ t(who) }}
          <span class="block text-xs text-slate-500">{{ about(who) }}</span>
        </span>
      </label>
    </fieldset>
  </section>
</template>
