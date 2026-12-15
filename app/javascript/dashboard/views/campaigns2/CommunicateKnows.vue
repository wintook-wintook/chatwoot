<!--
  Campaña con IA · Comunicar — pestaña «Qué sabe»: la información en UN solo campo (facts.notice) y las respuestas
  predefinidas de la empresa, que siempre consulta. Nada más: ni Catálogo, ni documentos, ni ligas
  (Motor2::Functions::CampaignCommunicate#only_sources). Qué hace si no sabe algo va en «Cómo platica» (NotFoundRule).
  .sync: brief (facts.notice)
-->
<script>
import { frontendURL } from 'dashboard/helper/URLHelper';

export default {
  name: 'CommunicateKnows',
  props: {
    brief: { type: Object, required: true },
    // Qué hay en las predefinidas (Motor2::SourceMap); vacío: no hay ninguna.
    canned: { type: String, default: '' },
  },
  emits: ['update:brief'],
  computed: {
    info() {
      return (this.brief.facts || {}).notice || '';
    },
    cannedUrl() {
      const { accountId } = this.$route.params;
      return frontendURL(`accounts/${accountId}/settings/canned-response/list`);
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CAMPAIGNS2.COMMUNICATE_FLOW.KNOWS.${key}`, params);
    },
    setInfo(text) {
      this.$emit('update:brief', {
        ...this.brief,
        facts: { ...(this.brief.facts || {}), notice: text },
      });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-4">
    <label class="block mb-0" data-test="communicate-info">
      <span class="field-label">{{ t('INFO') }}</span>
      <textarea
        :value="info"
        maxlength="1500"
        class="!mb-0 !h-48"
        :placeholder="t('INFO_PLACEHOLDER')"
        @input="setInfo($event.target.value)"
      />
      <span class="block text-xs text-slate-500">
        {{ t('INFO_HINT', { n: info.length }) }}
      </span>
    </label>
    <section
      class="flex flex-col gap-1 p-3 border rounded-md border-slate-100 dark:border-slate-700"
      data-test="canned"
    >
      <p class="m-0 text-sm font-semibold">{{ t('CANNED') }}</p>
      <p class="m-0 text-xs text-slate-500">
        {{ canned || t('NO_CANNED') }}
      </p>
      <a
        :href="cannedUrl"
        target="_blank"
        rel="noopener noreferrer"
        class="self-start text-xs text-woot-600 hover:underline"
      >
        {{ t('CANNED_LINK') }}
      </a>
    </section>
  </div>
</template>
