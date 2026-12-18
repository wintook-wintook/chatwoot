<!--
  Campaña con Vendedor IA — cómo se ve el correo del toque en la bandeja del contacto (asunto, remitente, bloques y
  firma), con las variables llenas de ejemplo ({{contacto}}, {{empresa}}, {{oferta}}, {{que_vence}}…).
  Conseguir prospectos: al final, los botones del correo (agendar / dudas / no: TrackingCampaigns::EmailChoices).
-->
<script>
import { fillCampaignText, sampleValues } from './campaignFlow';
import { isInserted, onlyImages, WIDTHS } from './emailFiles';

export default {
  name: 'EmailPreview',
  props: {
    subject: { type: String, default: '' },
    preheader: { type: String, default: '' }, // junto al asunto, antes de abrirlo
    from: { type: String, default: '' },
    blocks: { type: Array, default: () => [] },
    signature: { type: String, default: '' },
    signatureHtml: { type: String, default: '' }, // la del catálogo, con su diseño
    brief: { type: Object, default: () => ({}) },
    files: { type: Array, default: () => [] }, // los de la campaña
    attached: { type: Array, default: () => [] }, // ids de los adjuntos de este correo
    imageText: { type: String, default: 'below' }, // con solo imágenes: dónde escribe la IA
  },
  computed: {
    aiBelow() {
      return onlyImages(this.blocks) && this.imageText === 'below';
    },
    aiAbove() {
      return (
        !this.blocks.length ||
        (onlyImages(this.blocks) && this.imageText === 'above')
      );
    },
    // Conseguir prospectos: los botones prendidos, con su texto.
    choices() {
      const set = this.brief.email_choices;
      if (this.brief.kind !== 'appointments' || !set) return [];
      return ['book', 'doubts', 'no']
        .filter(key => set[key])
        .map(key => ({
          key,
          text:
            (set.texts || {})[key] ||
            this.$t(`CAMPAIGNS2.EMAIL_CHOICES.NAMES.${key}`),
        }));
    },
    attachments() {
      return this.attached
        .map(id => this.files.find(f => f.id === id))
        .filter(Boolean);
    },
  },
  methods: {
    inserted: isInserted,
    urlOf(block) {
      return (this.files.find(f => f.id === block.file) || {}).url;
    },
    widthOf(block) {
      return `${WIDTHS[block.width] || WIDTHS.medium}px`;
    },
    fill(text) {
      return fillCampaignText(text, sampleValues(this.brief));
    },
  },
};
</script>

<template>
  <div
    class="w-full overflow-hidden shrink-0 bg-white border rounded-lg shadow-sm dark:bg-slate-800 border-slate-100 dark:border-slate-700"
  >
    <div class="px-3 py-2 border-b border-slate-100 dark:border-slate-700">
      <p class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100">
        {{ fill(subject) || $t('CAMPAIGNS2.EMAIL.NO_SUBJECT') }}
        <span v-if="preheader" class="font-normal text-slate-500">
          - {{ fill(preheader) }}
        </span>
      </p>
      <p class="m-0 text-xs text-slate-500">{{ from }}</p>
    </div>
    <div
      class="flex flex-col gap-2 p-3 text-sm text-slate-700 dark:text-slate-200"
    >
      <p v-if="aiAbove" class="m-0 text-xs italic text-slate-500">
        {{ $t('CAMPAIGNS2.EMAIL.AI_PREVIEW') }}
      </p>
      <template v-for="(block, i) in blocks">
        <h3
          v-if="block.type === 'heading'"
          :key="i"
          class="m-0 text-base font-semibold"
        >
          {{ fill(block.text) }}
        </h3>
        <p
          v-else-if="block.type === 'text'"
          :key="i"
          class="m-0 whitespace-pre-line"
        >
          {{ fill(block.text) }}
        </p>
        <span
          v-else-if="block.type === 'button'"
          :key="i"
          class="self-start px-4 py-2 text-sm font-medium text-white rounded-md bg-woot-500"
        >
          {{ block.text }}
        </span>
        <img
          v-else-if="inserted(block) && urlOf(block)"
          :key="i"
          :src="urlOf(block)"
          :alt="block.text"
          class="h-auto max-w-full"
          :style="{ maxWidth: `min(100%, ${widthOf(block)})` }"
        />
        <img
          v-else-if="block.type === 'image' && block.url"
          :key="i"
          :src="block.url"
          :alt="block.text"
          class="max-w-full rounded-md"
        />
      </template>
      <p v-if="aiBelow" class="m-0 text-xs italic text-slate-500">
        {{ $t('CAMPAIGNS2.EMAIL.AI_PREVIEW') }}
      </p>
      <div
        v-if="choices.length"
        class="flex flex-col items-start gap-2"
        data-test="preview-choices"
      >
        <template v-for="c in choices">
          <span
            v-if="c.key === 'no'"
            :key="c.key"
            class="text-xs underline text-slate-500"
          >
            {{ c.text }}
          </span>
          <span
            v-else
            :key="c.key"
            class="px-4 py-2 text-sm font-medium rounded-md"
            :class="
              c.key === 'book'
                ? 'text-white bg-woot-500'
                : 'text-woot-500 bg-white border border-woot-500'
            "
          >
            {{ c.text }}
          </span>
        </template>
      </div>
      <p
        v-if="signature"
        class="pt-2 m-0 text-xs whitespace-pre-line border-t text-slate-500 border-slate-100 dark:border-slate-700"
      >
        {{ signature }}
      </p>
      <div
        v-if="signatureHtml"
        v-dompurify-html="signatureHtml"
        class="max-w-full overflow-x-auto dark:bg-white dark:px-2 dark:rounded-md"
        data-test="preview-signature"
      />
      <p class="m-0 text-[11px] text-slate-400">
        {{ $t('CAMPAIGNS2.EMAIL.UNSUBSCRIBE') }}
      </p>
      <div
        v-if="attachments.length"
        class="flex flex-wrap gap-2 pt-2 border-t border-slate-100 dark:border-slate-700"
        data-test="preview-attachments"
      >
        <span
          v-for="file in attachments"
          :key="file.id"
          class="inline-flex items-center max-w-full gap-1 px-2 py-1 text-xs border rounded-md border-slate-200 dark:border-slate-600"
        >
          <fluent-icon icon="attach" size="12" class="shrink-0" />
          <span class="truncate">{{ file.filename }}</span>
        </span>
      </div>
    </div>
  </div>
</template>
