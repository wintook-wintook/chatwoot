<!--
  Campaña con IA · Comunicar — la fecha y hora de UNA repetición, en su misma tarjeta (junto a su plantilla o su correo),
  y quitarla. at: el momento exacto (ISO con zona); en pantalla, la hora local del navegador.
-->
<script>
export default {
  name: 'RepeatDate',
  props: {
    at: { type: String, default: '' },
  },
  emits: ['change', 'remove'],
  computed: {
    local() {
      const d = new Date(this.at);
      if (Number.isNaN(d.getTime())) return '';
      const pad = v => String(v).padStart(2, '0');
      return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(
        d.getDate()
      )}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CAMPAIGNS2.COMMUNICATE_FLOW.REPEATS.${key}`, params);
    },
    change(event) {
      const d = new Date(event.target.value);
      if (!Number.isNaN(d.getTime())) this.$emit('change', d.toISOString());
    },
  },
};
</script>

<template>
  <div class="flex flex-wrap items-center gap-2 text-sm">
    {{ t('SENDS') }}
    <input
      :value="local"
      type="datetime-local"
      class="!mb-0 !w-56"
      @change="change"
    />
    <button
      type="button"
      class="text-xs text-red-600 hover:underline"
      @click="$emit('remove')"
    >
      {{ t('REMOVE') }}
    </button>
  </div>
</template>
