<!--
  Campaña con IA — dos partes de cómo atiende su agente (la campaña arma el suyo: TrackingCampaigns::CampaignAgent):
    knows  en «Qué sabe»: de dónde toma los precios, qué fuentes consulta y en qué orden
    notes  en «Cómo platica»: indicaciones
  Lo demás: el nombre en «Mensajes», la voz y el negocio en CampaignCompany y el relevo en CampaignTalk.
  v-model: { sources [], settings { price_source, instructions… } }
-->
<script>
import SourceOrder, {
  addSource,
} from 'dashboard/views/readyAgents/SourceOrder.vue';

export default {
  name: 'CampaignAttend',
  components: { SourceOrder },
  props: {
    value: { type: Object, required: true },
    section: { type: String, default: 'knows' },
    sources: { type: Array, default: () => [] },
    // Los precios al final y con otro título (Invitar: no son los del evento).
    pricesLast: { type: Boolean, default: false },
    // El ejemplo de «Indicaciones» de cada tipo.
    notesExample: { type: String, default: '' },
  },
  emits: ['input'],
  computed: {
    settings() {
      return this.value.settings || {};
    },
    priceOptions() {
      const options = this.sources
        .filter(s => s.kind === 'catalog' || s.kind === 'google_sheet')
        .map(s => ({ value: s.key, label: s.name, about: s.about }));
      return [
        ...options,
        { value: 'canned', label: this.$t('READY_AGENTS.KNOWS.PRICES.canned') },
        { value: 'none', label: this.$t('READY_AGENTS.KNOWS.PRICES.none') },
      ];
    },
    otherSources() {
      return this.sources.filter(
        s => s.key !== 'canned_response' && s.kind !== 'catalog'
      );
    },
  },
  methods: {
    set(field, val) {
      this.$emit('input', { ...this.value, [field]: val });
    },
    setSetting(key, val) {
      this.set('settings', { ...this.settings, [key]: val });
    },
    toggleSource(key) {
      const list = this.value.sources || [];
      this.set(
        'sources',
        list.includes(key) ? list.filter(k => k !== key) : addSource(list, key)
      );
    },
  },
};
</script>

<template>
  <div v-if="section === 'knows'" class="flex flex-col gap-2.5">
    <!-- Invitar: hasta abajo, porque no es el precio del evento sino lo que vende la empresa -->
    <div
      class="flex flex-col gap-2.5"
      :class="{
        'order-last pt-3 border-t border-slate-100 dark:border-slate-700':
          pricesLast && otherSources.length,
      }"
      data-test="price-source"
    >
      <span class="field-label">
        {{
          pricesLast
            ? $t('CAMPAIGNS2.ATTEND.SALES_TITLE')
            : $t('READY_AGENTS.KNOWS.PRICES.QUESTION')
        }}
      </span>
      <p v-if="pricesLast" class="m-0 text-xs text-slate-500">
        {{ $t('CAMPAIGNS2.ATTEND.SALES_HINT') }}
      </p>
      <label
        v-for="option in priceOptions"
        :key="option.value"
        class="flex items-start gap-2 text-sm"
      >
        <input
          type="radio"
          class="!m-0 mt-1"
          :checked="settings.price_source === option.value"
          @change="setSetting('price_source', option.value)"
        />
        <span>
          {{ option.label }}
          <span v-if="option.about" class="block text-xs text-slate-500">
            {{ option.about }}
          </span>
        </span>
      </label>
    </div>
    <span v-if="pricesLast && otherSources.length" class="field-label">
      {{ $t('CAMPAIGNS2.ATTEND.SOURCES_TITLE') }}
    </span>
    <label
      v-for="src in otherSources"
      :key="src.key"
      class="flex items-start gap-2 p-2 border rounded-md cursor-pointer border-slate-100 dark:border-slate-700"
    >
      <input
        type="checkbox"
        class="!m-0 mt-0.5 shrink-0"
        :checked="(value.sources || []).includes(src.key)"
        @change="toggleSource(src.key)"
      />
      <span class="text-sm">
        <span class="block font-medium">{{ src.name }}</span>
        <span class="block text-xs text-slate-500">{{ src.about }}</span>
      </span>
    </label>
    <SourceOrder
      :value="value.sources || []"
      :sources="sources"
      @input="set('sources', $event)"
    />
  </div>
  <label v-else class="block mb-0">
    <span class="field-label">
      {{ $t('CAMPAIGNS2.ATTEND.INSTRUCTIONS') }}
    </span>
    <textarea
      rows="4"
      class="!mb-0"
      :value="settings.instructions"
      :placeholder="
        notesExample || $t('CAMPAIGNS2.ATTEND.INSTRUCTIONS_PLACEHOLDER')
      "
      @input="setSetting('instructions', $event.target.value)"
    />
  </label>
</template>
