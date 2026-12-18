<!--
  Campaña con IA — pestaña «La campaña» (orden de los Agentes listos): el nombre (solo lo ven ustedes), por dónde sale
  y qué se manda en corto (offer_what: llena {{oferta}}). Lo que sabe la IA va en «Qué sabe».
  2026-12-15: Comunicar ya no pide «Qué comunicas»: {{oferta}} es el nombre (nameHint lo explica).
-->
<script>
import ChannelSelect from './ChannelSelect.vue';
import InfoTip from 'dashboard/components/widgets/InfoTip.vue';

export default {
  name: 'CampaignBasics',
  components: { ChannelSelect, InfoTip },
  props: {
    name: { type: String, default: '' },
    // El nombre que se arma solo si lo deja vacío.
    defaultName: { type: String, default: '' },
    inboxId: { type: [Number, String], default: '' },
    inboxes: { type: Array, default: () => [] },
    switchKey: { type: String, default: '' },
    what: { type: String, default: '' },
    // Ofrecer: qué ofreces se elige abajo (OfferProducts).
    noWhat: { type: Boolean, default: false },
    // Otra ayuda bajo el nombre (Comunicar: el cliente lo ve con {{oferta}}).
    nameHint: { type: String, default: '' },
  },
  emits: ['update:name', 'update:inboxId', 'update:what'],
  methods: {
    t(key) {
      return this.$t(`CAMPAIGNS2.COMMUNICATE_FLOW.CAMPAIGN.${key}`);
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-4">
    <label class="block mb-0">
      <span class="field-label">
        {{ t('NAME') }}
        <InfoTip v-if="!nameHint" :text="t('NAME_HINT')" />
      </span>
      <input
        :value="name"
        type="text"
        maxlength="120"
        class="!mb-0"
        :placeholder="defaultName"
        data-test="campaign-name"
        @input="$emit('update:name', $event.target.value)"
      />
      <!-- Comunicar: el nombre sale en los mensajes; eso se queda a la vista -->
      <span v-if="nameHint" class="block text-xs text-slate-500">
        {{ nameHint }}
      </span>
    </label>
    <ChannelSelect
      :value="inboxId"
      :inboxes="inboxes"
      :switch-key="switchKey"
      @input="$emit('update:inboxId', $event)"
    />
    <label v-if="!noWhat" class="block mb-0">
      <span class="field-label">
        {{ t('WHAT') }}
        <InfoTip :text="t('WHAT_HINT')" />
      </span>
      <input
        :value="what"
        type="text"
        maxlength="200"
        class="!mb-0"
        :placeholder="t('WHAT_PLACEHOLDER')"
        data-test="campaign-what"
        @input="$emit('update:what', $event.target.value)"
      />
    </label>
  </div>
</template>
