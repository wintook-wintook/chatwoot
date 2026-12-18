<!--
  Campaña con Vendedor IA — «Imágenes y archivos de esta oferta»: la foto del producto en promoción, el flyer del
  evento… Cada uno con su descripción (el vendedor no ve la imagen) y cuándo va: en el toque N, cuando muestre
  interés, cuando lo pida, al confirmar (Invitar) o «Desde el primer envío» (first: va con el primer toque; en correo,
  adjunto al primer correo). Los generales (catálogo, presentación) siguen en el vendedor. «Quitar» pide confirmación.
  «Reemplazar archivo» sube otro en su lugar y conserva su descripción y cuándo va.
  motor2_campaigns/:id/files (Motor2Campaigns::FilesController). Para subir, la campaña se guarda primero.
-->
<script>
import { useAlert } from 'dashboard/composables';
import Motor2CampaignsAPI from 'dashboard/api/motor2Campaigns';

const IMAGE_TYPES = ['image/jpeg', 'image/png'];
const MAX_FILES = 10;

export default {
  name: 'CampaignFiles',
  props: {
    campaignId: { type: [Number, String], default: null },
    save: { type: Function, required: true },
    kind: { type: String, default: 'offer' },
    isEmail: { type: Boolean, default: false },
    // Por correo, en los tipos donde cada correo lleva los suyos (emailFiles.js): aquí solo los que la IA manda en la
    // plática; los del correo se ponen en «Mensajes».
    talkOnly: { type: Boolean, default: false },
  },
  data() {
    return { files: [], uploading: false, replacingId: null };
  },
  computed: {
    // Solo momentos, no toques: la apertura y los toques en WhatsApp salen como plantilla (la imagen va en su
    // encabezado) y en correo «Cuando muestre interés» ya va adjunta al primer correo.
    flags() {
      // «confirm» = cuando lo logra: confirma el evento, agenda o compra, paga (cada tipo con su texto).
      if (this.kind === 'survey') return ['first', 'ask'];
      // Comunicar no persigue nada: con el mensaje o cuando lo pida.
      // Por WhatsApp el mensaje sale con su plantilla y ningún archivo va con él (va en su encabezado).
      if (this.kind === 'communicate')
        return this.isEmail && !this.talkOnly ? ['first', 'ask'] : ['ask'];
      const own = ['interest', 'confirm', 'ask'];
      return this.talkOnly ? own : ['first', ...own];
    },
    hintText() {
      if (this.talkOnly) return this.t('TALK_HINT');
      if (this.kind !== 'communicate') return this.t('HINT');
      return this.t(
        this.isEmail ? 'COMMUNICATE.EMAIL' : 'COMMUNICATE.WHATSAPP'
      );
    },
    // Con qué momento entra el archivo: sin ninguno marcado nunca se mandaría. Se puede cambiar.
    startMoment() {
      if (this.kind === 'communicate')
        return this.isEmail && !this.talkOnly ? 'first' : 'ask';
      return this.kind === 'survey' ? 'ask' : 'interest';
    },
    canAdd() {
      return this.files.length < MAX_FILES;
    },
  },
  watch: {
    campaignId: {
      immediate: true,
      handler(id) {
        if (id) this.load();
      },
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CAMPAIGNS2.FILES.${key}`, params);
    },
    // Los que solo van en un correo.
    mailOnly(file) {
      const rules = file.rules || {};
      const talks = rules.interest || rules.ask || rules.confirm;
      return !!rules.email || (this.talkOnly && !!rules.first && !talks);
    },
    whenLabel(key) {
      if (key === 'confirm' && this.kind !== 'invite') {
        return this.t(`WHEN.confirm_${this.kind}`);
      }
      return this.t(`WHEN.${key}`);
    },
    async load() {
      try {
        const { data } = await Motor2CampaignsAPI.files(this.campaignId);
        this.files = (data.files || []).filter(f => !this.mailOnly(f));
      } catch (e) {
        this.files = [];
      }
    },
    async onPick(event) {
      const picked = Array.from(event.target.files || []);
      event.target.value = '';
      if (!picked.length) return;
      const bad = picked.find(
        f => f.type.startsWith('image/') && !IMAGE_TYPES.includes(f.type)
      );
      if (bad) {
        useAlert(this.t('IMAGE_TYPE', { name: bad.name }));
        return;
      }
      this.uploading = true;
      try {
        const saved = await this.save();
        if (!saved) return;
        // Recién creada: el id llega en lo que regresa save() (el prop campaignId aún no cambia).
        const id = typeof saved === 'number' ? saved : this.campaignId;
        // eslint-disable-next-line no-restricted-syntax
        for (const file of picked.slice(0, MAX_FILES - this.files.length)) {
          // Uno por uno: cada uno trae su error (tamaño o tipo que WhatsApp no acepta).
          // eslint-disable-next-line no-await-in-loop
          const { data } = await Motor2CampaignsAPI.uploadFile(
            id,
            file,
            '',
            this.startMoment
          );
          this.files.push(data);
        }
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('UPLOAD_ERROR'));
      } finally {
        this.uploading = false;
      }
    },
    has(file, key) {
      return !!file.rules?.[key];
    },
    toggle(file, key) {
      this.update(file, { [key]: !this.has(file, key) });
    },
    setAbout(file, about) {
      if ((file.rules?.about || '') === about.trim()) return;
      this.update(file, { about: about.trim() });
    },
    async update(file, change) {
      const rules = { ...file.rules, ...change };
      try {
        const { data } = await Motor2CampaignsAPI.updateFile(
          this.campaignId,
          file.id,
          rules
        );
        Object.assign(file, data);
      } catch (e) {
        useAlert(this.t('UPDATE_ERROR'));
      }
    },
    async replace(file, event) {
      const [picked] = Array.from(event.target.files || []);
      event.target.value = '';
      if (!picked) return;
      if (
        picked.type.startsWith('image/') &&
        !IMAGE_TYPES.includes(picked.type)
      ) {
        useAlert(this.t('IMAGE_TYPE', { name: picked.name }));
        return;
      }
      this.replacingId = file.id;
      try {
        const { data } = await Motor2CampaignsAPI.replaceFile(
          this.campaignId,
          file.id,
          picked
        );
        Object.assign(file, data);
        useAlert(this.t('REPLACED'));
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('UPLOAD_ERROR'));
      } finally {
        this.replacingId = null;
      }
    },
    async remove(file) {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t('REMOVE_CONFIRM', { name: file.filename })))
        return;
      try {
        await Motor2CampaignsAPI.removeFile(this.campaignId, file.id);
        this.files = this.files.filter(f => f.id !== file.id);
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('REMOVE_ERROR'));
      }
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-2">
    <span class="field-label">
      {{ kind === 'communicate' ? t('COMMUNICATE.TITLE') : t('TITLE') }}
    </span>
    <p class="m-0 text-xs text-slate-500">{{ hintText }}</p>
    <div
      v-for="file in files"
      :key="file.id"
      class="flex flex-col gap-1 p-2 border rounded-md border-slate-100 dark:border-slate-700"
    >
      <div class="flex items-start gap-2">
        <img
          v-if="file.image && file.url"
          :src="file.url"
          :alt="file.name"
          class="object-cover w-12 h-12 rounded shrink-0"
        />
        <div class="flex-1 min-w-0">
          <p class="m-0 text-sm font-medium truncate">{{ file.filename }}</p>
          <input
            type="text"
            class="!mb-0 text-xs"
            maxlength="300"
            :value="file.rules.about"
            :placeholder="t('ABOUT_PLACEHOLDER')"
            @change="setAbout(file, $event.target.value)"
          />
          <p
            v-if="!file.rules.about"
            class="m-0 mt-0.5 text-[11px] text-amber-700"
          >
            {{ t('ABOUT_MISSING') }}
          </p>
        </div>
        <label
          class="inline-flex items-center gap-1 px-2 py-1 text-xs font-medium border rounded-md cursor-pointer shrink-0 text-slate-700 border-slate-200 hover:bg-slate-50 dark:text-slate-200 dark:border-slate-600 dark:hover:bg-slate-800"
        >
          <fluent-icon icon="arrow-swap" size="12" />
          {{ replacingId === file.id ? t('UPLOADING') : t('REPLACE') }}
          <input
            type="file"
            class="hidden"
            accept="image/jpeg,image/png,application/pdf,video/mp4"
            :disabled="replacingId === file.id"
            @change="replace(file, $event)"
          />
        </label>
        <button
          type="button"
          class="inline-flex items-center gap-1 px-2 py-1 text-xs font-medium text-red-700 border border-red-200 rounded-md shrink-0 hover:bg-red-50 dark:text-red-400 dark:border-red-800 dark:hover:bg-red-900/30"
          @click="remove(file)"
        >
          <fluent-icon icon="delete" size="12" />
          {{ t('REMOVE') }}
        </button>
      </div>
      <div class="flex flex-wrap gap-x-3 gap-y-1 text-xs">
        <label v-for="key in flags" :key="key" class="flex items-center gap-1">
          <input
            type="checkbox"
            class="!m-0"
            :checked="has(file, key)"
            @change="toggle(file, key)"
          />
          {{ whenLabel(key) }}
        </label>
      </div>
    </div>
    <label
      v-if="canAdd"
      class="self-start text-xs cursor-pointer text-woot-600 hover:underline"
    >
      {{ uploading ? t('UPLOADING') : t('ADD') }}
      <input
        type="file"
        multiple
        class="hidden"
        accept="image/jpeg,image/png,application/pdf,video/mp4"
        :disabled="uploading"
        @change="onPick"
      />
    </label>
    <p class="m-0 text-[11px] text-slate-500">
      {{
        kind === 'communicate' || talkOnly
          ? t('COMMUNICATE.LIMITS')
          : t('LIMITS')
      }}
    </p>
  </div>
</template>
