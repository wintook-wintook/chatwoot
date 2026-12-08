<!--
  Plan-Encuestas — la liga general de la encuesta y su QR (mostrador, expo, ticket impreso): copiar y descargar.
-->
<script>
import QRCode from 'qrcode';
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';

export default {
  name: 'SurveyShare',
  props: { survey: { type: Object, required: true } },
  data() {
    return { qr: '' };
  },
  computed: {
    url() {
      return this.survey.public_path
        ? `${window.location.origin}${this.survey.public_path}`
        : '';
    },
  },
  async mounted() {
    if (this.url) this.qr = await QRCode.toDataURL(this.url, { width: 320 });
  },
  methods: {
    t(key) {
      return this.$t(`SURVEYS.${key}`);
    },
    async copy() {
      await copyTextToClipboard(this.url);
      useAlert(this.t('SHARE.COPIED'));
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
      {{ t('SHARE.HINT') }}
    </p>
    <template v-if="url">
      <code class="p-2 text-xs break-all rounded bg-slate-50 dark:bg-slate-800">
        {{ url }}
      </code>
      <div class="flex gap-2">
        <woot-button size="small" icon="copy" @click="copy">
          {{ t('SHARE.COPY') }}
        </woot-button>
        <a
          v-if="qr"
          :href="qr"
          :download="`encuesta-${survey.id}.png`"
          class="px-3 py-1 text-sm border rounded-md border-slate-200"
        >
          {{ t('SHARE.DOWNLOAD') }}
        </a>
      </div>
      <img v-if="qr" :src="qr" alt="QR" class="w-48 h-48" />
    </template>
  </div>
</template>
