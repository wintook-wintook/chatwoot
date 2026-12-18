<script>
// Liga de prueba de un agente: el botón «Compartir prueba» que va junto al probador (agente ya guardado).
import ShareDemoModal from './ShareDemoModal.vue';

export default {
  components: { ShareDemoModal },
  props: {
    agentId: { type: Number, default: null },
    agentName: { type: String, default: '' },
  },
  data() {
    return { open: false };
  },
};
</script>

<template>
  <span v-if="agentId">
    <woot-button
      size="tiny"
      variant="smooth"
      icon="share"
      data-test="share-demo"
      @click="open = true"
    >
      {{ $t('AGENT_DEMOS.BUTTON') }}
    </woot-button>
    <ShareDemoModal
      v-if="open"
      :show="open"
      :agent-id="agentId"
      :agent-name="agentName"
      @close="open = false"
    />
  </span>
</template>
