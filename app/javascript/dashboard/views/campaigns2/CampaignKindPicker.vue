<!--
  Campaña con IA — elegir el tipo antes de entrar al asistente (Vender productos, Conseguir prospectos, Invitar, Reactivar, Recordar o renovar,
  Encuesta, Avisar): tarjetas con su descripción; un clic y listo (emite pick). Lo usan el cuadro de «Nueva campaña»
  (Campaigns.vue, después de elegir Motor 2.0) y el asistente si llega sin tipo. El tipo ya no se cambia adentro.
-->
<script>
// El orden en que se ven (2026-12-15, lo pidió el usuario). Reactivar ya no va aparte: es Vender productos con la
// audiencia «Clientes que ya no compran» (las de Reactivar que existan se siguen abriendo).
export const CAMPAIGN_KINDS = [
  'communicate',
  'appointments',
  'invite',
  'offer',
  'renew',
  'survey',
];

export default {
  name: 'CampaignKindPicker',
  emits: ['pick'],
  data() {
    return { kinds: CAMPAIGN_KINDS };
  },
};
</script>

<template>
  <div class="grid grid-cols-1 gap-2 sm:grid-cols-2">
    <button
      v-for="k in kinds"
      :key="k"
      type="button"
      class="flex flex-col items-start px-3 py-2 text-left border rounded-md border-slate-100 dark:border-slate-700 hover:border-woot-400 hover:bg-woot-25 dark:hover:bg-woot-900/20"
      :data-test="`kind-${k}`"
      @click="$emit('pick', k)"
    >
      <span
        class="w-full text-sm font-semibold text-left text-slate-800 dark:text-slate-100"
      >
        {{ $t(`CAMPAIGNS2.KINDS.${k}.TITLE`) }}
      </span>
      <span
        class="w-full text-xs leading-snug text-left text-slate-500 dark:text-slate-300"
      >
        {{ $t(`CAMPAIGNS2.KINDS.${k}.ABOUT`) }}
      </span>
    </button>
  </div>
</template>
