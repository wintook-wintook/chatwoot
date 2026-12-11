<!--
  El combo «Tono» de los agentes listos (Prospectos, Clientes, Cobranza y Vendedor de campaña), 2026-12-09.
  Por omisión «Igual que la empresa (Formal)»: el tono de Ajustes › Tu empresa › Cómo habla tu empresa. Cercano, Formal
  y Directo son la excepción solo para este agente. Es el único tono del agente (Motor2::Config#tone_key):
  «Personalizar para este agente» (AgentVoice) ya no trae tono propio.
  v-model: settings.tone ('empresa' | 'cercano' | 'formal' | 'directo'; vacío = 'empresa').
-->
<script>
import AiVoiceAPI from 'dashboard/api/aiVoice';

export const AGENT_TONES = ['empresa', 'cercano', 'formal', 'directo'];
const DEFAULT_COMPANY_TONE = 'cercano';

export default {
  name: 'AgentTone',
  model: { prop: 'value', event: 'input' },
  props: {
    value: { type: String, default: '' },
  },
  emits: ['input'],
  data() {
    return { companyTone: '' };
  },
  computed: {
    tones() {
      return AGENT_TONES;
    },
    selected() {
      return AGENT_TONES.includes(this.value) ? this.value : 'empresa';
    },
    companyLabel() {
      const tone = this.companyTone || DEFAULT_COMPANY_TONE;
      return this.$t(`READY_AGENTS.TONES.${tone}`);
    },
  },
  async mounted() {
    try {
      const { data } = await AiVoiceAPI.get();
      this.companyTone = (data.voice || {}).tone || '';
    } catch (e) {
      this.companyTone = '';
    }
  },
  methods: {
    label(tone) {
      if (tone === 'empresa')
        return this.$t('READY_AGENTS.AGENT_TONE.SAME_AS_COMPANY', {
          tone: this.companyLabel,
        });
      return this.$t(`READY_AGENTS.TONES.${tone}`);
    },
  },
};
</script>

<template>
  <label class="block">
    <span class="field-label">{{ $t('READY_AGENTS.AGENT_TONE.LABEL') }}</span>
    <select
      class="!mb-0"
      data-test="agent-tone"
      :value="selected"
      @change="$emit('input', $event.target.value)"
    >
      <option v-for="tone in tones" :key="tone" :value="tone">
        {{ label(tone) }}
      </option>
    </select>
    <span class="block mt-1 text-xs text-slate-500">
      {{ $t('READY_AGENTS.AGENT_TONE.HINT') }}
    </span>
  </label>
</template>
