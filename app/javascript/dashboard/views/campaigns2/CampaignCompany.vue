<!--
  Campaña con IA — pestaña «Tu empresa»: UNA sola pregunta, igual que tu empresa o distinto en esta campaña (antes eran
  tres: el tono, cómo habla y los datos del negocio, cada una con su «usar el de la empresa»). «Distinto» arranca con lo
  de la empresa y enseña los campos de los Agentes listos (AgentTone, AgentVoice, AgentBusiness). En correo, la firma.
  El nombre con el que se presenta va en «Mensajes».
  v-model: attend { email_signature, settings { tone, voice_mode, voice, business_mode, business_* } }
-->
<script>
import AiVoiceAPI from 'dashboard/api/aiVoice';
import { frontendURL } from 'dashboard/helper/URLHelper';
import AgentTone from 'dashboard/views/readyAgents/AgentTone.vue';
import AgentVoice from 'dashboard/views/readyAgents/AgentVoice.vue';
import AgentBusiness from 'dashboard/views/readyAgents/AgentBusiness.vue';
import { VOICE_FIELDS } from 'dashboard/views/readyAgents/CompanyVoice.vue';

const BUSINESS = ['what', 'who', 'coverage', 'why', 'practical'];
const DEFAULT_TONE = 'cercano';

export default {
  name: 'CampaignCompany',
  components: { AgentTone, AgentVoice, AgentBusiness },
  props: {
    value: { type: Object, required: true },
    isEmail: { type: Boolean, default: false },
  },
  emits: ['input'],
  data() {
    return {
      voice: {},
      business: {},
      loaded: false,
      hadSignature: !!(this.value.email_signature || '').trim(),
    };
  },
  computed: {
    settings() {
      return this.value.settings || {};
    },
    mode() {
      const s = this.settings;
      const own =
        s.voice_mode === 'own' ||
        s.business_mode === 'own' ||
        !['', 'empresa'].includes(s.tone || '');
      return own ? 'own' : 'company';
    },
    // Lo de la empresa, en corto.
    summary() {
      const business = key =>
        this.$t(`READY_AGENTS.BUSINESS.${key.toUpperCase()}`);
      return [
        {
          label: this.$t('READY_AGENTS.AGENT_TONE.LABEL'),
          text: this.$t(
            `READY_AGENTS.TONES.${this.voice.tone || DEFAULT_TONE}`
          ),
        },
        { label: business('what'), text: this.business.what },
        { label: business('practical'), text: this.business.practical },
      ].filter(row => (row.text || '').trim());
    },
    companyUrl() {
      return frontendURL(
        `accounts/${this.$route.params.accountId}/tracking-dashboard/company-voice`
      );
    },
  },
  async mounted() {
    try {
      const { data } = await AiVoiceAPI.get();
      this.voice = data.voice || {};
      this.business = data.business?.fixed || {};
    } finally {
      this.loaded = true;
    }
  },
  methods: {
    t(key) {
      return this.$t(`CAMPAIGNS2.COMPANY.${key}`);
    },
    setSettings(settings) {
      this.$emit('input', { ...this.value, settings });
    },
    setMode(mode) {
      const own = mode === 'own';
      const voice = {};
      VOICE_FIELDS.filter(key => own && key !== 'tone').forEach(key => {
        voice[key] = this.voice[key] || '';
      });
      const business = Object.fromEntries(
        BUSINESS.map(key => [
          `business_${key}`,
          own ? this.business[key] || '' : '',
        ])
      );
      this.setSettings({
        ...this.settings,
        ...business,
        tone: own ? this.voice.tone || DEFAULT_TONE : 'empresa',
        voice_mode: mode,
        voice,
        business_mode: mode,
      });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-4">
    <fieldset
      class="flex flex-col gap-3 p-3 border rounded-md border-slate-100 dark:border-slate-700"
    >
      <legend class="!mb-0 px-1 text-sm font-semibold">
        {{ t('QUESTION') }}
      </legend>
      <label class="flex items-start gap-2 mb-0 text-sm">
        <input
          type="radio"
          class="!m-0 mt-1"
          value="company"
          :checked="mode === 'company'"
          @change="setMode('company')"
        />
        <span>
          {{ t('SAME') }}
          <span class="text-xs text-slate-500">
            {{ $t('READY_AGENTS.TALK.RECOMMENDED') }}
          </span>
        </span>
      </label>
      <div
        v-if="mode === 'company' && loaded"
        class="flex flex-col gap-1 p-2 ml-6 text-xs rounded-md bg-slate-25 text-slate-600 dark:bg-slate-800 dark:text-slate-300"
        data-test="company-summary"
      >
        <p v-for="row in summary" :key="row.label" class="m-0">
          <span class="font-medium">{{ `${row.label}:` }}</span>
          {{ row.text }}
        </p>
        <a
          :href="companyUrl"
          target="_blank"
          rel="noopener noreferrer"
          class="self-start text-woot-600 hover:underline"
        >
          {{ $t('READY_AGENTS.AGENT_VOICE.EDIT_COMPANY') }}
        </a>
      </div>
      <label class="flex items-start gap-2 mb-0 text-sm">
        <input
          type="radio"
          class="!m-0 mt-1"
          value="own"
          :disabled="!loaded"
          :checked="mode === 'own'"
          @change="setMode('own')"
        />
        <span>
          {{ t('OWN') }}
          <span class="block text-xs text-slate-500">{{ t('OWN_ABOUT') }}</span>
        </span>
      </label>
    </fieldset>
    <template v-if="mode === 'own'">
      <AgentTone
        :value="settings.tone"
        @input="setSettings({ ...settings, tone: $event })"
      />
      <AgentVoice bare :value="settings" @input="setSettings" />
      <AgentBusiness bare :value="settings" @input="setSettings" />
    </template>
    <!-- La firma se escoge en «Mensajes» (SignaturePicker); esta, de texto, solo si la campaña ya tenía una -->
    <label
      v-if="isEmail && hadSignature"
      class="block mb-0"
      data-test="signature"
    >
      <span class="field-label">
        {{ $t('CAMPAIGNS2.ATTEND.SIGNATURE') }}
      </span>
      <textarea
        rows="3"
        maxlength="1000"
        :value="value.email_signature"
        :placeholder="$t('CAMPAIGNS2.ATTEND.SIGNATURE_PLACEHOLDER')"
        @input="
          $emit('input', { ...value, email_signature: $event.target.value })
        "
      />
    </label>
  </div>
</template>
