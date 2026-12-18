<!--
  Catálogos › Firmas de correo — armar una firma: los datos a la izquierda y cómo queda a la derecha. El diseño lo hace el
  servidor (EmailSignatures::Html), así la vista es igual a lo que llega.
  signature: la que se edita ({} = nueva) · emit: close · saved
-->
<script>
import { useAlert } from 'dashboard/composables';
import EmailSignaturesAPI from 'dashboard/api/emailSignatures';

const LAYOUTS = ['left', 'top', 'text', 'image'];
const TEXTS = [
  'person',
  'role',
  'company',
  'phone',
  'whatsapp',
  'email',
  'website',
  'address',
];
const SOCIALS = ['facebook', 'instagram', 'linkedin', 'tiktok', 'youtube'];
const IMAGE_TYPES = ['image/jpeg', 'image/png', 'image/gif'];
const MAX_BYTES = 2 * 1024 * 1024;
const WAIT_MS = 350;

const readAsUrl = file =>
  new Promise(resolve => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result);
    reader.readAsDataURL(file);
  });

export default {
  name: 'SignatureEditor',
  props: {
    signature: { type: Object, required: true },
    logoUrl: { type: String, default: '' },
    company: { type: String, default: '' },
  },
  emits: ['close', 'saved'],
  data() {
    const s = this.signature;
    const isNew = !s.id;
    return {
      form: {
        name: s.name || '',
        layout: s.layout || 'left',
        color: s.color || '#1f5fbf',
        principal: !!s.principal,
        data: isNew
          ? { company: this.company, use_logo: !!this.logoUrl }
          : { ...s.data },
      },
      // Por imagen: el archivo nuevo, cómo se ve y si se quitó la que tenía.
      files: { image: null, banner: null },
      urls: { image: s.image_url || '', banner: s.banner_url || '' },
      removed: { image: false, banner: false },
      html: s.html || '',
      saving: false,
      timer: null,
    };
  },
  computed: {
    isNew() {
      return !this.signature.id;
    },
    layouts() {
      return LAYOUTS;
    },
    texts() {
      return TEXTS;
    },
    socials() {
      return SOCIALS;
    },
    wantsImage() {
      return this.form.layout !== 'text';
    },
    wantsText() {
      return this.form.layout !== 'image';
    },
    // El logo de la empresa: si hay uno, no subió otra imagen y la firma no es una sola imagen.
    canUseLogo() {
      return !!this.logoUrl && !this.urls.image && this.wantsText;
    },
  },
  watch: {
    form: { deep: true, handler: 'refreshSoon' },
    urls: { deep: true, handler: 'refreshSoon' },
  },
  mounted() {
    this.refresh();
  },
  beforeDestroy() {
    clearTimeout(this.timer);
  },
  methods: {
    t(key, params) {
      return this.$t(`EMAIL_SIGNATURES.${key}`, params);
    },
    setData(key, value) {
      this.form.data = { ...this.form.data, [key]: value };
    },
    refreshSoon() {
      clearTimeout(this.timer);
      this.timer = setTimeout(this.refresh, WAIT_MS);
    },
    async refresh() {
      const { layout, color, data } = this.form;
      try {
        const answer = await EmailSignaturesAPI.preview({
          id: this.signature.id,
          layout,
          color,
          data: JSON.stringify(data),
          image_data: this.files.image ? this.urls.image : undefined,
          banner_data: this.files.banner ? this.urls.banner : undefined,
          remove_image: this.removed.image,
          remove_banner: this.removed.banner,
        });
        this.html = answer.data.html;
      } catch (e) {
        // se queda la última vista
      }
    },
    async pick(key, event) {
      const [file] = Array.from(event.target.files || []);
      event.target.value = '';
      if (!file) return;
      if (!IMAGE_TYPES.includes(file.type)) {
        useAlert(this.t('IMAGE_TYPE'));
        return;
      }
      if (file.size > MAX_BYTES) {
        useAlert(this.t('TOO_BIG'));
        return;
      }
      const url = await readAsUrl(file);
      this.files = { ...this.files, [key]: file };
      this.removed = { ...this.removed, [key]: false };
      this.urls = { ...this.urls, [key]: url };
    },
    drop(key) {
      this.files = { ...this.files, [key]: null };
      this.removed = { ...this.removed, [key]: true };
      this.urls = { ...this.urls, [key]: '' };
    },
    async save() {
      if (!this.form.name.trim()) {
        useAlert(this.t('NAME_MISSING'));
        return;
      }
      this.saving = true;
      try {
        await EmailSignaturesAPI.save(this.signature.id, {
          ...this.form,
          principal: this.form.principal ? true : undefined,
          image: this.files.image,
          banner: this.files.banner,
          remove_image: this.removed.image,
          remove_banner: this.removed.banner,
        });
        this.$emit('saved');
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('ERROR'));
      } finally {
        this.saving = false;
      }
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-4">
    <header class="flex flex-wrap items-center justify-between gap-2">
      <h1 class="m-0 text-xl font-semibold text-slate-900 dark:text-slate-25">
        {{ isNew ? t('NEW') : t('EDIT_TITLE', { name: signature.name }) }}
      </h1>
      <div class="flex gap-2">
        <woot-button
          variant="clear"
          color-scheme="secondary"
          @click="$emit('close')"
        >
          {{ t('CANCEL') }}
        </woot-button>
        <woot-button :is-loading="saving" data-test="save" @click="save">
          {{ t('SAVE') }}
        </woot-button>
      </div>
    </header>
    <div class="grid items-start gap-6 lg:grid-cols-2">
      <div class="flex flex-col gap-4">
        <label class="block mb-0">
          <span class="field-label">{{ t('NAME') }}</span>
          <input
            v-model="form.name"
            type="text"
            maxlength="80"
            class="!mb-0"
            :placeholder="t('NAME_PLACEHOLDER')"
            data-test="name"
          />
          <span class="text-xs text-slate-500">{{ t('NAME_HINT') }}</span>
        </label>

        <fieldset class="p-0 m-0 border-0">
          <legend class="field-label">{{ t('LAYOUT') }}</legend>
          <div class="flex flex-wrap gap-2">
            <button
              v-for="key in layouts"
              :key="key"
              type="button"
              class="px-3 py-1 text-sm border rounded-md"
              :class="
                form.layout === key
                  ? 'border-woot-500 text-woot-700 bg-woot-25 dark:bg-woot-900/20 dark:text-woot-200'
                  : 'border-slate-200 dark:border-slate-600 text-slate-700 dark:text-slate-200'
              "
              @click="form.layout = key"
            >
              {{ t(`LAYOUTS.${key}`) }}
            </button>
          </div>
          <p
            v-if="form.layout === 'image'"
            class="m-0 mt-1 text-xs text-slate-500"
          >
            {{ t('WHOLE_HINT') }}
          </p>
        </fieldset>

        <section
          v-if="wantsImage"
          class="flex flex-col gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-700"
        >
          <span class="field-label">
            {{ t(wantsText ? 'IMAGE' : 'WHOLE_IMAGE') }}
          </span>
          <div class="flex flex-wrap items-center gap-3">
            <img
              v-if="urls.image"
              :src="urls.image"
              alt=""
              class="object-contain w-20 h-20 bg-white border rounded-md border-slate-100"
            />
            <label
              class="mb-0 text-sm font-medium cursor-pointer text-woot-600 hover:underline"
            >
              {{ t(urls.image ? 'CHANGE' : 'UPLOAD') }}
              <input
                type="file"
                class="hidden"
                accept="image/jpeg,image/png,image/gif"
                data-test="image"
                @change="pick('image', $event)"
              />
            </label>
            <button
              v-if="urls.image"
              type="button"
              class="text-sm text-red-600 hover:underline"
              @click="drop('image')"
            >
              {{ t('REMOVE') }}
            </button>
          </div>
          <label v-if="canUseLogo" class="flex items-center gap-2 mb-0 text-sm">
            <input
              type="checkbox"
              class="!m-0"
              :checked="form.data.use_logo"
              @change="setData('use_logo', $event.target.checked)"
            />
            {{ t('USE_LOGO') }}
          </label>
          <input
            type="url"
            class="!mb-0 text-sm"
            :value="form.data.image_link"
            :placeholder="t('IMAGE_LINK')"
            @input="setData('image_link', $event.target.value)"
          />
          <span class="text-xs text-slate-500">{{ t('IMAGE_HINT') }}</span>
        </section>

        <section v-if="wantsText" class="grid gap-3 sm:grid-cols-2">
          <label v-for="key in texts" :key="key" class="block mb-0">
            <span class="field-label">{{ t(`FIELDS.${key}`) }}</span>
            <input
              type="text"
              class="!mb-0"
              maxlength="200"
              :value="form.data[key]"
              :placeholder="t(`PLACEHOLDERS.${key}`)"
              :data-test="`field-${key}`"
              @input="setData(key, $event.target.value)"
            />
          </label>
          <label class="flex items-center gap-2 mb-0 text-sm">
            {{ t('COLOR') }}
            <input
              v-model="form.color"
              type="color"
              class="!w-12 !h-8 !p-0.5 !mb-0 cursor-pointer"
            />
          </label>
        </section>

        <details v-if="wantsText">
          <summary class="text-sm font-medium cursor-pointer">
            {{ t('SOCIALS') }}
          </summary>
          <div class="grid gap-3 mt-2 sm:grid-cols-2">
            <label v-for="key in socials" :key="key" class="block mb-0">
              <span class="field-label">{{ t(`FIELDS.${key}`) }}</span>
              <input
                type="url"
                class="!mb-0"
                :value="form.data[key]"
                :placeholder="t('LINK_PLACEHOLDER')"
                @input="setData(key, $event.target.value)"
              />
            </label>
          </div>
        </details>

        <section
          class="flex flex-col gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-700"
        >
          <span class="field-label">{{ t('BANNER') }}</span>
          <div class="flex flex-wrap items-center gap-3">
            <img
              v-if="urls.banner"
              :src="urls.banner"
              alt=""
              class="object-contain h-16 bg-white border rounded-md max-w-[12rem] border-slate-100"
            />
            <label
              class="mb-0 text-sm font-medium cursor-pointer text-woot-600 hover:underline"
            >
              {{ t(urls.banner ? 'CHANGE' : 'UPLOAD') }}
              <input
                type="file"
                class="hidden"
                accept="image/jpeg,image/png,image/gif"
                data-test="banner"
                @change="pick('banner', $event)"
              />
            </label>
            <button
              v-if="urls.banner"
              type="button"
              class="text-sm text-red-600 hover:underline"
              @click="drop('banner')"
            >
              {{ t('REMOVE') }}
            </button>
          </div>
          <input
            v-if="urls.banner"
            type="url"
            class="!mb-0 text-sm"
            :value="form.data.banner_link"
            :placeholder="t('IMAGE_LINK')"
            @input="setData('banner_link', $event.target.value)"
          />
          <span class="text-xs text-slate-500">{{ t('BANNER_HINT') }}</span>
        </section>

        <label class="block mb-0">
          <span class="field-label">{{ t('FINAL_TEXT') }}</span>
          <textarea
            rows="2"
            maxlength="1000"
            class="!mb-0"
            :value="form.data.final_text"
            :placeholder="t('FINAL_TEXT_PLACEHOLDER')"
            @input="setData('final_text', $event.target.value)"
          />
        </label>
        <label
          v-if="!signature.principal"
          class="flex items-center gap-2 mb-0 text-sm"
        >
          <input v-model="form.principal" type="checkbox" class="!m-0" />
          {{ t('PRINCIPAL_CHECK') }}
        </label>
      </div>

      <div class="flex flex-col gap-2 lg:sticky lg:top-0">
        <span class="text-xs font-medium text-slate-600 dark:text-slate-300">
          {{ t('PREVIEW') }}
        </span>
        <div
          v-dompurify-html="html || t('BLANK')"
          class="px-4 py-2 overflow-x-auto text-sm bg-white border rounded-lg text-slate-500 border-slate-100"
          data-test="preview"
        />
      </div>
    </div>
  </div>
</template>
