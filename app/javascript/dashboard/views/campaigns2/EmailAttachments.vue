<!--
  Campaña por correo — «Adjuntar archivo»: los que llegan solo como adjuntos de ESTE correo, también si son imágenes (para
  que se vean al abrirlo está «Insertar imagen» en EmailEditor). Dice cuánto pesa el correo con todo (tope 10 MB).
  value: los ids de los archivos de la campaña (touches.emails[n].files).
-->
<script>
import { useAlert } from 'dashboard/composables';
import { MAX_BYTES, mb, uploadProblem } from './emailFiles';

export default {
  name: 'EmailAttachments',
  model: { prop: 'value', event: 'input' },
  props: {
    value: { type: Array, default: () => [] },
    files: { type: Array, default: () => [] },
    bytes: { type: Number, default: 0 },
    upload: { type: Function, required: true },
  },
  emits: ['input'],
  data() {
    return { uploading: false };
  },
  computed: {
    list() {
      return this.value
        .map(id => this.files.find(f => f.id === id))
        .filter(Boolean);
    },
    heavy() {
      return this.bytes > MAX_BYTES;
    },
  },
  methods: {
    mb,
    t(key, params) {
      return this.$t(`CAMPAIGNS2.EMAIL.FILE.${key}`, params);
    },
    async onPick(event) {
      const picked = Array.from(event.target.files || []);
      event.target.value = '';
      const problem = picked.map(f => uploadProblem(f)).find(Boolean);
      if (problem) {
        useAlert(this.t(problem));
        return;
      }
      this.uploading = true;
      const added = [];
      // eslint-disable-next-line no-restricted-syntax
      for (const file of picked) {
        // Uno por uno: cada uno trae su error.
        // eslint-disable-next-line no-await-in-loop
        const saved = await this.upload(file);
        if (saved) added.push(saved.id);
      }
      this.uploading = false;
      if (added.length) this.$emit('input', [...this.value, ...added]);
    },
    remove(id) {
      this.$emit(
        'input',
        this.value.filter(other => other !== id)
      );
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-1" data-test="email-attachments">
    <div
      v-for="file in list"
      :key="file.id"
      class="flex items-center gap-2 px-2 py-1 text-sm border rounded-md border-slate-100 dark:border-slate-700"
    >
      <fluent-icon icon="attach" size="14" class="text-slate-500 shrink-0" />
      <span class="flex-1 min-w-0 truncate">{{ file.filename }}</span>
      <span class="text-xs text-slate-500 shrink-0">
        {{ t('MB', { n: mb(file.byte_size || 0) }) }}
      </span>
      <button
        type="button"
        class="px-1 text-slate-400 hover:text-red-600 shrink-0"
        :title="$t('CAMPAIGNS2.EMAIL.REMOVE')"
        @click="remove(file.id)"
      >
        <fluent-icon icon="dismiss" size="14" />
      </button>
    </div>
    <div class="flex flex-wrap items-center gap-x-3 gap-y-1">
      <label
        class="inline-flex items-center gap-1 text-xs font-medium cursor-pointer text-woot-600 hover:underline"
      >
        <fluent-icon icon="attach" size="12" />
        {{ uploading ? t('UPLOADING') : t('ATTACH') }}
        <input
          type="file"
          multiple
          class="hidden"
          accept="image/jpeg,image/png,image/gif,application/pdf,.doc,.docx,.xls,.xlsx,.ppt,.pptx"
          :disabled="uploading"
          @change="onPick"
        />
      </label>
      <span
        v-if="bytes"
        class="text-xs"
        :class="heavy ? 'text-red-600' : 'text-slate-500'"
      >
        {{ t(heavy ? 'HEAVY' : 'WEIGHT', { n: mb(bytes) }) }}
      </span>
    </div>
    <p class="m-0 text-xs text-slate-500">{{ t('ATTACH_HINT') }}</p>
  </div>
</template>
