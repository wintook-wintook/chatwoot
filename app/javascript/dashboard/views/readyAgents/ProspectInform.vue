<!--
  «Atención a prospectos» que informa y no califica (2026-12-30, para cualquier giro; Motor2::Functions::ProspectInform).
  Tres opciones apagadas de fábrica; sin tocarlas, el agente sigue como siempre. v-model = form.settings.
  part: 'mode' (solo informar), 'offers' (precio y ofertas paso a paso) o 'farewell' (despedida sin cerrar).
-->
<script>
export default {
  name: 'ProspectInform',
  props: {
    value: { type: Object, required: true },
    part: { type: String, required: true },
  },
  emits: ['input'],
  methods: {
    t(key) {
      return this.$t(`READY_AGENTS.INFORM.${key}`);
    },
    set(key, val) {
      this.$emit('input', { ...this.value, [key]: val });
    },
  },
};
</script>

<template>
  <label v-if="part === 'mode'" class="flex items-start gap-2 text-sm">
    <input
      type="checkbox"
      class="!m-0 mt-1"
      data-test="attend-mode"
      :checked="value.attend_mode === 'inform'"
      @change="set('attend_mode', $event.target.checked ? 'inform' : '')"
    />
    <span>
      {{ t('MODE') }}
      <span class="block text-xs text-slate-500">{{ t('MODE_HINT') }}</span>
    </span>
  </label>
  <label v-else-if="part === 'offers'" class="block">
    <span class="field-label">{{ t('OFFERS') }}</span>
    <input
      type="text"
      :value="value.offer_steps || ''"
      maxlength="300"
      class="!mb-1"
      data-test="offer-steps"
      :placeholder="t('OFFERS_PLACEHOLDER')"
      @input="set('offer_steps', $event.target.value)"
    />
    <span class="block text-xs text-slate-500">{{ t('OFFERS_HINT') }}</span>
  </label>
  <label v-else class="block">
    <span class="field-label">{{ t('FAREWELL') }}</span>
    <textarea
      :value="value.farewell_message || ''"
      rows="4"
      maxlength="1000"
      class="!mb-1"
      data-test="farewell"
      :placeholder="t('FAREWELL_PLACEHOLDER')"
      @input="set('farewell_message', $event.target.value)"
    />
    <span class="block text-xs text-slate-500">{{ t('FAREWELL_HINT') }}</span>
  </label>
</template>
