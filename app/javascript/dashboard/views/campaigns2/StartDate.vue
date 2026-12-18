<!--
  Campaña con IA — cuándo sale el primer mensaje: en cuanto la lances o en otra fecha. La misma en «Mensajes» (en la
  tarjeta del primer mensaje, como las repeticiones) y en «Pruébalo y lanza» (LaunchPlan): es el mismo dato.
  start: now | later · at: fecha y hora local (AAAA-MM-DDTHH:MM)
-->
<script>
export default {
  name: 'StartDate',
  props: {
    start: { type: String, default: 'now' },
    at: { type: String, default: '' },
  },
  emits: ['change'],
  methods: {
    t(key) {
      return this.$t(`CAMPAIGNS2.LAUNCH_PLAN.${key}`);
    },
  },
};
</script>

<template>
  <div
    class="flex flex-wrap items-center gap-x-4 gap-y-2 text-sm"
    data-test="start-date"
  >
    <span>{{ t('START') }}</span>
    <label
      v-for="value in ['now', 'later']"
      :key="value"
      class="flex items-center gap-2 mb-0 text-sm"
    >
      <input
        type="radio"
        class="!m-0"
        :value="value"
        :checked="start === value"
        @change="$emit('change', { start: value })"
      />
      {{ t(value) }}
    </label>
    <input
      v-if="start === 'later'"
      :value="at"
      type="datetime-local"
      class="!mb-0 !w-56"
      @change="$emit('change', { scheduled_for: $event.target.value })"
    />
  </div>
</template>
