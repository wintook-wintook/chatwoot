<!--
  Campaña con Vendedor IA — el correo de un toque, por bloques (título, texto, botón, imagen), como los editores
  de los líderes pero sencillo. Sale como markdown (body) y guarda los bloques para volver a abrirlo igual.
  Sin bloques, lo escribe el agente con IA para cada contacto. v-model: { body, blocks }.
  rich (Comunicar, Invitar y Ofrecer): la imagen se sube o se elige de las de la campaña, con tamaño y liga, y va dentro
  del correo donde está el bloque (emailFiles.js); si solo hay imágenes, image_text dice quién pone el texto.
-->
<script>
import { useAlert } from 'dashboard/composables';
import {
  imageMarkdown,
  isInserted,
  newImage,
  onlyImages,
  uploadProblem,
} from './emailFiles';

const TYPES = ['heading', 'text', 'button', 'image'];

export const toMarkdown = blocks =>
  (blocks || [])
    .map(b => {
      const text = (b.text || '').trim();
      const url = (b.url || '').trim();
      if (b.type === 'heading') return text ? `## ${text}` : '';
      if (b.type === 'button') return text && url ? `[${text}](${url})` : '';
      if (isInserted(b)) return imageMarkdown(b);
      if (b.type === 'image')
        return url ? `![${text || 'imagen'}](${url})` : '';
      return text;
    })
    .filter(Boolean)
    .join('\n\n');

export default {
  name: 'EmailEditor',
  model: { prop: 'value', event: 'input' },
  props: {
    value: { type: Object, required: true },
    signature: { type: String, default: '' },
    // Las variables que tiene este tipo de campaña ({{ultima_compra}} en Reactivar, {{que_vence}} en Recordar…).
    vars: { type: Array, default: () => ['contacto', 'empresa'] },
    // Una repetición de Comunicar: vacía, sale el mismo correo del primer mensaje.
    sameAsFirst: { type: Boolean, default: false },
    // Con solo imágenes: 'below' | 'above' (la IA escribe el texto) | 'none' (solo la imagen).
    defaultText: { type: String, default: 'below' },
    rich: { type: Boolean, default: false },
    files: { type: Array, default: () => [] },
    // Sube un archivo a la campaña (la guarda primero) → el archivo, o null si no se pudo.
    upload: { type: Function, default: null },
  },
  emits: ['input'],
  data() {
    return { uploading: null };
  },
  computed: {
    images() {
      return this.files.filter(f => f.image && f.url);
    },
    asksText() {
      return this.rich && onlyImages(this.blocks);
    },
    imageText() {
      return this.value.image_text || this.defaultText;
    },
    types() {
      return this.rich ? TYPES.filter(type => type !== 'image') : TYPES;
    },
    blocks() {
      return this.value.blocks || [];
    },
  },
  methods: {
    t(key) {
      return this.$t(`CAMPAIGNS2.EMAIL.${key}`);
    },
    emit(blocks) {
      const value = { ...this.value, blocks, body: toMarkdown(blocks) };
      if (this.rich && onlyImages(blocks) && !value.image_text)
        value.image_text = this.defaultText;
      this.$emit('input', value);
    },
    setImageText(value) {
      this.$emit('input', { ...this.value, image_text: value });
    },
    fileOf(block) {
      return this.files.find(f => f.id === block.file) || {};
    },
    patch(i, changes) {
      this.emit(
        this.blocks.map((b, j) => (j === i ? { ...b, ...changes } : b))
      );
    },
    // «Subir imagen»: en un bloque nuevo (i = null) o en lugar de la que tiene.
    async pickImage(event, i = null) {
      const [file] = Array.from(event.target.files || []);
      event.target.value = '';
      if (!file) return;
      const problem = uploadProblem(file, { image: true });
      if (problem) {
        useAlert(this.t(`FILE.${problem}`));
        return;
      }
      this.uploading = i === null ? 'new' : i;
      const saved = await this.upload(file);
      this.uploading = null;
      if (!saved) return;
      if (i === null) this.emit([...this.blocks, newImage(saved)]);
      else this.patch(i, { file: saved.id });
    },
    reuse(id) {
      const file = this.images.find(f => f.id === Number(id));
      if (file) this.emit([...this.blocks, newImage(file)]);
    },
    inserted: isInserted,
    add(type) {
      this.emit([...this.blocks, { type, text: '', url: '' }]);
    },
    set(i, field, val) {
      this.emit(
        this.blocks.map((b, j) => (j === i ? { ...b, [field]: val } : b))
      );
    },
    remove(i) {
      this.emit(this.blocks.filter((_b, j) => j !== i));
    },
    move(i, dir) {
      const list = [...this.blocks];
      const j = i + dir;
      if (j < 0 || j >= list.length) return;
      [list[i], list[j]] = [list[j], list[i]];
      this.emit(list);
    },
    insertVar(i, name) {
      const b = this.blocks[i];
      this.set(i, 'text', `${b.text || ''}{{${name}}}`);
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-2">
    <p v-if="!blocks.length" class="m-0 text-xs text-slate-500">
      {{ t(sameAsFirst ? 'SAME_AS_FIRST' : 'AI_WRITES') }}
    </p>
    <div
      v-for="(block, i) in blocks"
      :key="i"
      class="flex flex-col gap-1 p-2 border rounded-md border-slate-100 dark:border-slate-700"
    >
      <div class="flex items-center justify-between gap-2">
        <span class="text-xs font-medium text-slate-600 dark:text-slate-300">
          {{ t(`TYPES.${block.type}`) }}
        </span>
        <span class="flex items-center gap-1">
          <button
            type="button"
            class="px-1 text-slate-400 hover:text-slate-700"
            :title="t('UP')"
            @click="move(i, -1)"
          >
            <fluent-icon icon="chevron-up" size="14" />
          </button>
          <button
            type="button"
            class="px-1 text-slate-400 hover:text-slate-700"
            :title="t('DOWN')"
            @click="move(i, 1)"
          >
            <fluent-icon icon="chevron-down" size="14" />
          </button>
          <button
            type="button"
            class="px-1 text-slate-400 hover:text-red-600"
            :title="t('REMOVE')"
            @click="remove(i)"
          >
            <fluent-icon icon="dismiss" size="14" />
          </button>
        </span>
      </div>
      <div
        v-if="inserted(block)"
        class="flex flex-wrap items-start gap-3"
        data-test="inserted-image"
      >
        <img
          v-if="fileOf(block).url"
          :src="fileOf(block).url"
          :alt="block.text"
          class="object-contain w-24 h-24 border rounded-md bg-slate-50 border-slate-100 dark:bg-slate-900 dark:border-slate-700 shrink-0"
        />
        <div class="flex flex-col flex-1 gap-2 min-w-[12rem]">
          <div class="flex flex-wrap items-center gap-2">
            <select
              class="!mb-0 !w-auto text-sm"
              :aria-label="t('FILE.SIZE')"
              :value="block.width"
              @change="patch(i, { width: $event.target.value })"
            >
              <option
                v-for="size in ['small', 'medium', 'full']"
                :key="size"
                :value="size"
              >
                {{ t(`FILE.SIZES.${size}`) }}
              </option>
            </select>
            <label
              class="text-xs font-medium cursor-pointer text-woot-600 hover:underline"
            >
              {{ uploading === i ? t('FILE.UPLOADING') : t('FILE.CHANGE') }}
              <input
                type="file"
                class="hidden"
                accept="image/jpeg,image/png,image/gif"
                :disabled="uploading !== null"
                @change="pickImage($event, i)"
              />
            </label>
          </div>
          <input
            type="text"
            class="!mb-0 text-sm"
            maxlength="150"
            :value="block.text"
            :placeholder="t('FILE.ALT')"
            @input="set(i, 'text', $event.target.value)"
          />
          <input
            type="url"
            class="!mb-0 text-sm"
            :value="block.link"
            :placeholder="t('FILE.LINK')"
            @input="set(i, 'link', $event.target.value)"
          />
        </div>
      </div>
      <textarea
        v-else-if="block.type === 'text'"
        rows="4"
        class="!mb-0"
        :value="block.text"
        :placeholder="t('TEXT_PLACEHOLDER')"
        @input="set(i, 'text', $event.target.value)"
      />
      <input
        v-else
        type="text"
        class="!mb-0"
        :value="block.text"
        :placeholder="t(`PLACEHOLDER.${block.type}`)"
        @input="set(i, 'text', $event.target.value)"
      />
      <input
        v-if="
          !inserted(block) &&
          (block.type === 'button' || block.type === 'image')
        "
        type="url"
        class="!mb-0"
        :value="block.url"
        :placeholder="t(`URL.${block.type}`)"
        @input="set(i, 'url', $event.target.value)"
      />
      <span
        v-if="block.type === 'text' || block.type === 'heading'"
        class="flex gap-2"
      >
        <button
          v-for="name in vars"
          :key="name"
          type="button"
          class="px-2 text-xs rounded bg-slate-50 dark:bg-slate-700 text-woot-600"
          @click="insertVar(i, name)"
        >
          {{ t(`VAR.${name}`) }}
        </button>
      </span>
    </div>
    <div class="flex flex-wrap gap-2">
      <woot-button
        v-for="type in types"
        :key="type"
        size="tiny"
        variant="smooth"
        color-scheme="secondary"
        icon="add"
        type="button"
        @click="add(type)"
      >
        {{ t(`TYPES.${type}`) }}
      </woot-button>
      <label
        v-if="rich"
        class="inline-flex items-center gap-1 px-2 !mb-0 text-xs font-medium rounded-md cursor-pointer h-6 bg-slate-50 text-slate-700 hover:bg-slate-100 dark:bg-slate-700 dark:text-slate-100"
        data-test="insert-image"
      >
        <fluent-icon icon="image" size="12" />
        {{ uploading === 'new' ? t('FILE.UPLOADING') : t('FILE.INSERT') }}
        <input
          type="file"
          class="hidden"
          accept="image/jpeg,image/png,image/gif"
          :disabled="uploading !== null"
          @change="pickImage($event)"
        />
      </label>
      <select
        v-if="rich && images.length"
        class="!mb-0 !w-auto !h-7 !py-0 text-xs"
        :aria-label="t('FILE.REUSE')"
        value=""
        @change="
          reuse($event.target.value);
          $event.target.value = '';
        "
      >
        <option value="">{{ t('FILE.REUSE') }}</option>
        <option v-for="f in images" :key="f.id" :value="f.id">
          {{ f.filename }}
        </option>
      </select>
    </div>
    <label v-if="asksText" class="block text-sm" data-test="image-text">
      <span class="field-label">{{ t('FILE.TEXT.TITLE') }}</span>
      <select
        class="!mb-0"
        :value="imageText"
        @change="setImageText($event.target.value)"
      >
        <option
          v-for="key in ['below', 'above', 'none']"
          :key="key"
          :value="key"
        >
          {{ t(`FILE.TEXT.${key}`) }}
        </option>
      </select>
    </label>
    <p v-if="signature" class="m-0 text-xs text-slate-500">
      {{ t('SIGNATURE') }}
    </p>
  </div>
</template>
