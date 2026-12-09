<!--
  «Cómo habla tu empresa»: lo general que toman el Seguimiento IA y todos los Agentes listos
  (no los Agentes a medida, que son otro motor). Lo particular de cada agente o seguimiento
  manda sobre esto. «Probar» arma un mensaje de ejemplo con lo del formulario, sin guardar.
  Las plantillas de seguimiento están en Catálogos › Plantillas de seguimiento (2026-11-30); ?tab=plantillas lleva allá.
  Datos del negocio (2026-11-17): de la cuenta, para todos los agentes (Agentes listos,
  Seguimiento IA y Motor 2.0): los de «Tu negocio» y renglones libres (FichaBusiness).
-->
<script>
import { useAlert } from 'dashboard/composables';
import AiVoiceAPI from 'dashboard/api/aiVoice';
import FichaBusiness from '../contactTrackings/ficha/FichaBusiness.vue';

const T = 'AI_VOICE';
export const VOICE_FIELDS = [
  'who',
  'tone',
  'style',
  'signature',
  'roles',
  'after_hours',
  'never',
  'words',
];
const LONG = ['roles', 'never', 'words'];
// Tono (2026-12-09): combo; el detalle fino va en «Detalle del estilo» (style). Vacío = cercano.
export const COMPANY_TONES = ['cercano', 'formal', 'directo'];
// Formato de los mensajes (2026-12-09, AgentBase::MessageFormat): la primera opción es la de omisión.
export const FORMAT_OPTIONS = {
  emojis: ['one', 'none', 'free'],
  signature: ['first', 'always', 'never'],
  spacing: ['airy', 'compact'],
  bold: ['key', 'never'],
};
const formatDefaults = () => ({
  ...Object.fromEntries(
    Object.entries(FORMAT_OPTIONS).map(([k, list]) => [k, list[0]])
  ),
  notes: '',
});
export const BUSINESS_FIXED = ['what', 'who', 'coverage', 'why', 'practical'];

export default {
  name: 'CompanyVoice',
  components: { FichaBusiness },
  // Dentro de Ajustes › Tu empresa (Plan-Organizador-Sectores): sin su propio título.
  props: { embedded: { type: Boolean, default: false } },
  data() {
    return {
      voice: Object.fromEntries(VOICE_FIELDS.map(k => [k, ''])),
      business: {
        fixed: Object.fromEntries(BUSINESS_FIXED.map(k => [k, ''])),
        rows: [],
      },
      businessFixed: BUSINESS_FIXED,
      format: formatDefaults(),
      guided: true,
      suggesting: false,
      tips: [],
      loading: true,
      saving: false,
      testing: false,
      kind: 'follow_up',
      sample: '',
      sampleError: '',
    };
  },
  computed: {
    fields() {
      return VOICE_FIELDS.map(key => ({ key, long: LONG.includes(key) }));
    },
    tones() {
      return COMPANY_TONES;
    },
    formatOptions() {
      return FORMAT_OPTIONS;
    },
  },
  mounted() {
    // Ligas viejas a la pestaña de plantillas: ahora están en Catálogos.
    if (this.$route?.query?.tab === 'plantillas') {
      this.$router
        .replace({ name: 'follow_up_presets', params: this.$route.params })
        .catch(() => {});
      return;
    }
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async load() {
      try {
        const { data } = await AiVoiceAPI.get();
        this.voice = { ...this.voice, ...data.voice };
        if (!COMPANY_TONES.includes(this.voice.tone))
          this.voice.tone = COMPANY_TONES[0];
        this.applyBusiness(data.business);
        this.format = { ...formatDefaults(), ...(data.format || {}) };
        this.guided = data.guided !== false;
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      } finally {
        this.loading = false;
      }
    },
    async save() {
      this.saving = true;
      try {
        const { data } = await AiVoiceAPI.update(
          this.voice,
          this.business,
          this.format,
          this.guided
        );
        this.voice = { ...this.voice, ...data.voice };
        this.format = { ...formatDefaults(), ...(data.format || {}) };
        this.applyBusiness(data.business);
        useAlert(this.t('SAVED'));
      } catch (e) {
        useAlert(this.t('SAVE_ERROR'));
      } finally {
        this.saving = false;
      }
    },
    applyBusiness(business) {
      if (!business) return;
      this.business = {
        fixed: { ...this.business.fixed, ...(business.fixed || {}) },
        rows: business.rows || [],
      };
    },
    // «Armarlo con Dali»: acomoda los combos con lo que escribió y sugiere (sin guardar).
    async suggest() {
      this.suggesting = true;
      this.tips = [];
      try {
        const { data } = await AiVoiceAPI.formatSuggest(
          this.format.notes,
          this.format
        );
        this.format = { ...this.format, ...data.format };
        this.tips = data.tips || [];
        useAlert(this.t('FORMAT.SUGGESTED'));
      } catch (e) {
        useAlert(this.t('FORMAT.SUGGEST_ERROR'));
      } finally {
        this.suggesting = false;
      }
    },
    async test() {
      this.testing = true;
      this.sample = '';
      this.sampleError = '';
      try {
        const { data } = await AiVoiceAPI.preview(
          this.voice,
          this.kind,
          this.format
        );
        this.sample = data.message;
      } catch (e) {
        this.sampleError = e?.response?.data?.error || this.t('TEST_ERROR');
      } finally {
        this.testing = false;
      }
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col w-full"
    :class="embedded ? '' : 'h-full p-6 overflow-y-auto'"
  >
    <header v-if="!embedded" class="mb-5 max-w-3xl">
      <h1 class="m-0 text-xl font-semibold text-slate-900 dark:text-slate-25">
        {{ t('TITLE') }}
      </h1>
      <p class="m-0 mt-1 text-sm text-slate-500 dark:text-slate-400">
        {{ t('SUBTITLE') }}
      </p>
    </header>
    <p v-if="loading" class="text-sm text-slate-500">
      {{ t('LOADING') }}
    </p>
    <div v-else class="grid gap-6 lg:grid-cols-[3fr_2fr] max-w-5xl">
      <form class="flex flex-col gap-4" @submit.prevent="save">
        <label v-for="f in fields" :key="f.key" class="flex flex-col gap-1">
          <span class="text-sm font-medium text-slate-700 dark:text-slate-200">
            {{ t(`FIELDS.${f.key.toUpperCase()}.LABEL`) }}
          </span>
          <select
            v-if="f.key === 'tone'"
            v-model="voice.tone"
            class="!mb-0 text-sm"
            data-test="voice-tone"
          >
            <option v-for="tone in tones" :key="tone" :value="tone">
              {{ t(`TONES.${tone}`) }}
            </option>
          </select>
          <textarea
            v-else-if="f.long"
            v-model="voice[f.key]"
            rows="3"
            maxlength="600"
            class="!mb-0 text-sm"
            :data-test="`voice-${f.key}`"
            :placeholder="t(`FIELDS.${f.key.toUpperCase()}.PLACEHOLDER`)"
          />
          <input
            v-else
            v-model="voice[f.key]"
            type="text"
            maxlength="600"
            class="!mb-0 text-sm"
            :data-test="`voice-${f.key}`"
            :placeholder="t(`FIELDS.${f.key.toUpperCase()}.PLACEHOLDER`)"
          />
        </label>
        <section
          class="flex flex-col gap-3 pt-4 border-t border-slate-100 dark:border-slate-700"
          data-test="voice-format"
        >
          <h2
            class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
          >
            {{ t('FORMAT.TITLE') }}
          </h2>
          <p class="m-0 text-sm text-slate-500 dark:text-slate-400">
            {{ t('FORMAT.HINT') }}
          </p>
          <div class="grid gap-3 sm:grid-cols-2">
            <label
              v-for="(list, key) in formatOptions"
              :key="key"
              class="flex flex-col gap-1"
            >
              <span
                class="text-sm font-medium text-slate-700 dark:text-slate-200"
              >
                {{ t(`FORMAT.${key.toUpperCase()}.LABEL`) }}
              </span>
              <select
                v-model="format[key]"
                class="!mb-0 text-sm"
                :data-test="`format-${key}`"
              >
                <option v-for="option in list" :key="option" :value="option">
                  {{ t(`FORMAT.${key.toUpperCase()}.${option.toUpperCase()}`) }}
                </option>
              </select>
            </label>
          </div>
          <label class="flex flex-col gap-1">
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
            >
              {{ t('FORMAT.NOTES.LABEL') }}
            </span>
            <textarea
              v-model="format.notes"
              rows="3"
              maxlength="600"
              class="!mb-0 text-sm"
              data-test="format-notes"
              :placeholder="t('FORMAT.NOTES.PLACEHOLDER')"
            />
          </label>
          <div>
            <woot-button
              variant="smooth"
              icon="wand"
              :is-loading="suggesting"
              data-test="format-suggest"
              @click.prevent="suggest"
            >
              {{ t('FORMAT.SUGGEST') }}
            </woot-button>
          </div>
          <label class="flex items-start gap-2 text-sm" data-test="guided">
            <input v-model="guided" type="checkbox" class="!m-0 mt-1" />
            <span>
              <span class="font-medium text-slate-700 dark:text-slate-200">
                {{ t('FORMAT.GUIDED') }}
              </span>
              <span class="block text-xs text-slate-500">
                {{ t('FORMAT.GUIDED_HINT') }}
              </span>
            </span>
          </label>
          <ul
            v-if="tips.length"
            class="p-3 m-0 text-sm list-disc list-inside rounded-md bg-amber-50 text-amber-800 dark:bg-amber-900/30 dark:text-amber-200"
            data-test="format-tips"
          >
            <li v-for="tip in tips" :key="tip">{{ tip }}</li>
          </ul>
        </section>
        <section
          class="flex flex-col gap-3 pt-4 border-t border-slate-100 dark:border-slate-700"
          data-test="voice-business"
        >
          <h2
            class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
          >
            {{ t('BUSINESS.TITLE') }}
          </h2>
          <p class="m-0 text-sm text-slate-500 dark:text-slate-400">
            {{ t('BUSINESS.HINT') }}
          </p>
          <label
            v-for="key in businessFixed"
            :key="key"
            class="flex flex-col gap-1"
          >
            <span
              class="text-sm font-medium text-slate-700 dark:text-slate-200"
            >
              {{ t(`BUSINESS.FIXED.${key.toUpperCase()}`) }}
            </span>
            <input
              v-model="business.fixed[key]"
              type="text"
              maxlength="600"
              class="!mb-0 text-sm"
              :data-test="`business-${key}`"
            />
          </label>
          <span class="text-sm font-medium text-slate-700 dark:text-slate-200">
            {{ t('BUSINESS.ROWS') }}
          </span>
          <FichaBusiness v-model="business.rows" />
        </section>
        <div>
          <woot-button
            type="submit"
            :is-loading="saving"
            data-test="voice-save"
          >
            {{ t('SAVE') }}
          </woot-button>
        </div>
      </form>

      <aside
        class="flex flex-col gap-3 p-4 border rounded-xl h-fit border-slate-100 dark:border-slate-700 bg-slate-25 dark:bg-slate-800/50"
      >
        <h2
          class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ t('TEST.TITLE') }}
        </h2>
        <p class="m-0 text-sm text-slate-500 dark:text-slate-400">
          {{ t('TEST.HINT') }}
        </p>
        <select v-model="kind" class="!mb-0 text-sm" data-test="voice-kind">
          <option value="follow_up">{{ t('TEST.FOLLOW_UP') }}</option>
          <option value="prospects">{{ t('TEST.PROSPECTS') }}</option>
        </select>
        <div>
          <woot-button
            variant="smooth"
            icon="play-circle"
            :is-loading="testing"
            data-test="voice-test"
            @click="test"
          >
            {{ t('TEST.BUTTON') }}
          </woot-button>
        </div>
        <p
          v-if="sample"
          class="m-0 p-3 text-sm whitespace-pre-line bg-white rounded-lg text-slate-800 dark:bg-slate-900 dark:text-slate-100"
          data-test="voice-sample"
        >
          {{ sample }}
        </p>
        <p v-if="sampleError" class="m-0 text-sm text-red-600">
          {{ sampleError }}
        </p>
        <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
          {{ t('USED_BY') }}
        </p>
      </aside>
    </div>
  </div>
</template>
