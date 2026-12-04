<!--
  Catálogos › Plantillas de seguimiento (2026-11-30; antes pestaña de «Cómo habla tu empresa»): las recetas del
  Seguimiento IA, en su propia pantalla.
-->
<script>
import FollowUpPresets from './FollowUpPresets.vue';

export default {
  name: 'FollowUpPresetsPage',
  components: { FollowUpPresets },
};
</script>

<template>
  <div class="flex flex-col w-full h-full p-6 overflow-y-auto">
    <header class="max-w-3xl mb-5">
      <h1 class="m-0 text-xl font-semibold text-slate-900 dark:text-slate-25">
        {{ $t('AI_VOICE.TABS.PRESETS') }}
      </h1>
    </header>
    <FollowUpPresets />
  </div>
</template>
