<!--
  Un ⓘ junto a un título o campo: la explicación sale al pasar el mouse (o al tocarlo: queda con foco), en lugar de un
  renglón de letra chica debajo (2026-12-18). Solo para explicar; los avisos y errores siguen a la vista.
    <InfoTip :text="t('EMAIL.PREHEADER_HINT')" />
-->
<script>
export default {
  name: 'InfoTip',
  props: {
    text: { type: String, required: true },
  },
};
</script>

<template>
  <button
    v-tooltip.top="{ content: text, trigger: 'hover focus' }"
    type="button"
    class="inline-flex items-center align-middle text-slate-400 hover:text-woot-500 focus:text-woot-500 ml-1 p-0 bg-transparent border-0 cursor-help"
    :aria-label="text"
    data-test="info-tip"
    @click.prevent
  >
    <fluent-icon icon="info" size="14" />
  </button>
</template>
