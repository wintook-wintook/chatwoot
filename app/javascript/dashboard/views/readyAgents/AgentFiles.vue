<!--
  Agentes listos — «Imágenes y archivos» del agente (los tres asistentes: prospectos, clientes y
  campaña). Cada archivo lleva una descripción (el agente no ve la imagen: con eso sabe cuándo sirve
  y no inventa lo que trae) y cuándo se manda; las opciones dependen de la función (`kind`).
    · Agente ya guardado (agentId): se sube al momento.
    · Agente nuevo: se queda en la lista y el asistente lo sube al guardar (emite `pending`).
  v-model = reglas por nombre: { foto-paquete: { about, ask, interest, confirm, welcome, booking, first,
  tickets: [], attempts: [] } }. first = «Desde el primer envío»: va con el primer toque (en correo, adjunto al
  primer correo; ContactTrackings::AttemptFiles).
  «Quitar» pide confirmación y avisa si no se pudo. «Reemplazar archivo» sube otro con el mismo nombre: su descripción y
  su regla (van por nombre) se quedan. (Motor2::Functions::Form#assign_files, Motor2::Skills::Files).
  Vendedor de campaña: estos archivos se copian a cada campaña nueva (TrackingCampaigns::SellerFiles); en una campaña
  ya creada se cambian en la campaña.
  WhatsApp: imagen JPG/PNG hasta 5 MB, video o audio hasta 16 MB, documento hasta 100 MB.
-->
<script>
import { useAlert } from 'dashboard/composables';
import AiAgentAttachmentsAPI from 'dashboard/api/aiAgentAttachments';
import {
  nameFromFile,
  uniqueName,
} from '../contactTrackings/ficha/FichaFiles.vue';

const T = 'READY_AGENTS.FILES';
const MB = 1024 * 1024;
const IMAGE_TYPES = ['image/jpeg', 'image/png'];
const LIMITS = { image: 5, video: 16, audio: 16 };
const DOCUMENT_LIMIT = 100;
const ACCEPT = 'image/jpeg,image/png,application/pdf,video/mp4';
// Qué momentos tiene cada función.
const OPTIONS = {
  campaign_seller: ['first', 'interest', 'ask', 'confirm'],
  prospects: ['ask', 'welcome', 'booking'],
  customers: ['ask', 'tickets'],
};

export const blankRule = () => ({
  about: '',
  ask: true,
  welcome: false,
  interest: false,
  confirm: false,
  booking: false,
  first: false,
  tickets: [],
  attempts: [],
  // Plan-Venta-Unidades U2 — «Cuando se hable de…» (Atención a prospectos): palabras separadas por coma.
  topics: '',
});

// ¿WhatsApp lo acepta? Regresa la llave del error o null.
export const fileProblem = file => {
  const type = file.type || '';
  const kind = type.split('/')[0];
  if (kind === 'image' && !IMAGE_TYPES.includes(type)) return 'IMAGE_TYPE';
  const limit = LIMITS[kind] || DOCUMENT_LIMIT;
  return file.size > limit * MB ? 'TOO_BIG' : null;
};

export default {
  name: 'AgentFiles',
  model: { prop: 'value', event: 'input' },
  props: {
    value: { type: Object, default: () => ({}) },
    kind: { type: String, required: true },
    agentId: { type: Number, default: null },
    // Vendedor de campaña: cuántos toques tiene (botones «En el toque N»).
    touches: { type: Number, default: 0 },
    // Vendedor de campaña › Invitar: «Al confirmar el evento».
    invite: { type: Boolean, default: false },
    // Atención a prospectos con citas: «Al agendar».
    booking: { type: Boolean, default: false },
  },
  emits: ['input', 'pending'],
  data() {
    return {
      saved: [],
      pending: [],
      uploading: false,
      replacing: null,
      accept: ACCEPT,
    };
  },
  computed: {
    options() {
      return (OPTIONS[this.kind] || ['ask']).filter(option => {
        if (option === 'confirm') return this.invite;
        if (option === 'booking') return this.booking;
        return true;
      });
    },
    touchList() {
      return Array.from({ length: this.touches || 0 }, (_, i) => i + 1);
    },
    // Los subidos y los que esperan a que se guarde el agente, con su regla.
    rows() {
      return [
        ...this.saved.map(f => ({ ...f, pending: false })),
        ...this.pending.map(p => ({
          name: p.name,
          filename: p.file.name,
          content_type: p.file.type,
          url: p.preview,
          pending: true,
        })),
      ];
    },
  },
  watch: {
    agentId: {
      immediate: true,
      handler() {
        this.load();
      },
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async load() {
      if (!this.agentId) return;
      try {
        const { data } = await AiAgentAttachmentsAPI.list(this.agentId);
        this.saved = data;
      } catch (e) {
        this.saved = [];
      }
    },
    rule(name) {
      return { ...blankRule(), ...(this.value[name] || {}) };
    },
    setRule(name, field, val) {
      this.$emit('input', {
        ...this.value,
        [name]: { ...this.rule(name), [field]: val },
      });
    },
    isOn(name, option) {
      const r = this.rule(name);
      return option === 'tickets' ? r.tickets.includes('*') : !!r[option];
    },
    toggle(name, option) {
      if (option === 'tickets')
        this.setRule(name, 'tickets', this.isOn(name, 'tickets') ? [] : ['*']);
      else this.setRule(name, option, !this.rule(name)[option]);
    },
    toggleTouch(name, n) {
      const list = this.rule(name).attempts;
      this.setRule(
        name,
        'attempts',
        list.includes(n) ? list.filter(i => i !== n) : [...list, n].sort()
      );
    },
    isImage(row) {
      return (row.content_type || '').startsWith('image/');
    },
    async add(event) {
      const files = Array.from(event.target.files || []);
      event.target.value = '';
      const ok = files.filter(file => {
        const problem = fileProblem(file);
        if (problem) useAlert(this.t(problem, { name: file.name }));
        return !problem;
      });
      const rules = { ...this.value };
      const taken = this.rows.map(r => r.name);
      const added = ok.map(file => {
        const name = uniqueName(nameFromFile(file.name), taken);
        taken.push(name);
        // La primera foto suele ser «la del producto»: por omisión va al mostrar interés.
        rules[name] = {
          ...blankRule(),
          interest: this.kind === 'campaign_seller',
        };
        return { name, file };
      });
      this.$emit('input', rules);
      if (this.agentId) await this.upload(added);
      else {
        this.pending = [
          ...this.pending,
          ...added.map(a => ({
            ...a,
            preview: a.file.type.startsWith('image/')
              ? URL.createObjectURL(a.file)
              : null,
          })),
        ];
        this.$emit(
          'pending',
          this.pending.map(({ name, file }) => ({ name, file }))
        );
      }
    },
    async upload(list) {
      this.uploading = true;
      try {
        await Promise.all(
          list.map(item => AiAgentAttachmentsAPI.upload(this.agentId, item))
        );
      } catch (e) {
        useAlert(e.response?.data?.message || this.t('UPLOAD_ERROR'));
      } finally {
        this.uploading = false;
        this.load();
      }
    },
    // Otro archivo con el mismo nombre: la descripción y la regla (por nombre) no se tocan.
    async replace(row, event) {
      const [file] = Array.from(event.target.files || []);
      event.target.value = '';
      if (!file) return;
      const problem = fileProblem(file);
      if (problem) {
        useAlert(this.t(problem, { name: file.name }));
        return;
      }
      if (row.pending) {
        this.pending = this.pending.map(p =>
          p.name === row.name
            ? {
                ...p,
                file,
                preview: file.type.startsWith('image/')
                  ? URL.createObjectURL(file)
                  : null,
              }
            : p
        );
        this.$emit(
          'pending',
          this.pending.map(({ name, file: f }) => ({ name, file: f }))
        );
        return;
      }
      this.replacing = row.name;
      try {
        await AiAgentAttachmentsAPI.replace(this.agentId, row.id, file);
        useAlert(this.t('REPLACED'));
      } catch (e) {
        useAlert(
          e.response?.data?.message ||
            e.response?.data?.error ||
            this.t('UPLOAD_ERROR')
        );
      } finally {
        this.replacing = null;
        this.load();
      }
    },
    async remove(row) {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t('REMOVE_CONFIRM', { name: row.name }))) return;
      if (row.pending) {
        this.pending = this.pending.filter(p => p.name !== row.name);
        this.$emit(
          'pending',
          this.pending.map(({ name, file }) => ({ name, file }))
        );
      } else {
        try {
          await AiAgentAttachmentsAPI.remove(this.agentId, row.id);
        } catch (e) {
          useAlert(
            e.response?.data?.message ||
              e.response?.data?.error ||
              this.t('REMOVE_ERROR')
          );
          return;
        }
        this.load();
      }
      const rules = { ...this.value };
      delete rules[row.name];
      this.$emit('input', rules);
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-2">
    <p
      v-if="kind === 'campaign_seller'"
      class="p-2 m-0 text-xs rounded-md bg-slate-25 dark:bg-slate-800 text-slate-600 dark:text-slate-300"
    >
      {{ t('FIRST_MESSAGE') }}
    </p>
    <p
      v-if="kind === 'campaign_seller'"
      class="p-2 m-0 text-xs rounded-md text-amber-800 bg-amber-50 dark:text-amber-200 dark:bg-amber-900/20"
    >
      {{ t('CAMPAIGN_COPY') }}
    </p>
    <p class="m-0 text-xs text-slate-500">{{ t('HINT') }}</p>
    <div
      v-for="row in rows"
      :key="row.name"
      class="flex flex-col gap-1.5 p-2 border rounded-md border-slate-100 dark:border-slate-700"
    >
      <div class="flex items-center gap-2">
        <img
          v-if="isImage(row) && row.url"
          :src="row.url"
          :alt="row.name"
          class="object-cover w-10 h-10 rounded"
        />
        <span
          v-else
          class="flex items-center justify-center w-10 h-10 text-lg rounded bg-slate-100 dark:bg-slate-700"
        >
          <fluent-icon icon="document" size="18" />
        </span>
        <span class="flex-1 min-w-0">
          <span class="block text-sm font-medium truncate">{{ row.name }}</span>
          <span class="block text-xs truncate text-slate-500">
            {{ row.pending ? t('PENDING') : row.filename }}
          </span>
        </span>
        <label
          class="inline-flex items-center gap-1 px-2 py-1 text-xs font-medium border rounded-md cursor-pointer shrink-0 text-slate-700 border-slate-200 hover:bg-slate-50 dark:text-slate-200 dark:border-slate-600 dark:hover:bg-slate-800"
        >
          <fluent-icon icon="arrow-swap" size="12" />
          {{ replacing === row.name ? t('UPLOADING') : t('REPLACE') }}
          <input
            type="file"
            class="hidden"
            :accept="accept"
            :disabled="replacing === row.name"
            @change="replace(row, $event)"
          />
        </label>
        <button
          type="button"
          class="inline-flex items-center gap-1 px-2 py-1 text-xs font-medium text-red-700 border border-red-200 rounded-md shrink-0 hover:bg-red-50 dark:text-red-400 dark:border-red-800 dark:hover:bg-red-900/30"
          @click="remove(row)"
        >
          <fluent-icon icon="delete" size="12" />
          {{ t('REMOVE') }}
        </button>
      </div>
      <input
        :value="rule(row.name).about"
        type="text"
        maxlength="200"
        class="!mb-0 h-8 text-sm"
        :placeholder="t('ABOUT_PLACEHOLDER')"
        @input="setRule(row.name, 'about', $event.target.value)"
      />
      <span
        v-if="!rule(row.name).about.trim()"
        class="text-xs text-amber-700 dark:text-amber-400"
      >
        {{ t('ABOUT_MISSING') }}
      </span>
      <input
        v-if="kind === 'prospects'"
        :value="rule(row.name).topics || ''"
        type="text"
        maxlength="200"
        class="!mb-0 h-8 text-sm"
        :placeholder="t('TOPICS_PLACEHOLDER')"
        @input="setRule(row.name, 'topics', $event.target.value)"
      />
      <div class="flex flex-wrap gap-x-3 gap-y-1">
        <label
          v-for="option in options"
          :key="option"
          class="flex items-center gap-1 text-xs"
        >
          <input
            type="checkbox"
            class="!m-0"
            :checked="isOn(row.name, option)"
            @change="toggle(row.name, option)"
          />
          {{ t(`WHEN.${option}`) }}
        </label>
        <label
          v-for="n in touchList"
          :key="`touch-${n}`"
          class="flex items-center gap-1 text-xs"
        >
          <input
            type="checkbox"
            class="!m-0"
            :checked="rule(row.name).attempts.includes(n)"
            @change="toggleTouch(row.name, n)"
          />
          {{ t('WHEN.touch', { n }) }}
        </label>
      </div>
    </div>
    <label
      class="flex items-center justify-center gap-2 p-3 text-sm border border-dashed rounded-md cursor-pointer border-slate-300 text-woot-600 dark:border-slate-600"
    >
      <fluent-icon icon="add" size="14" />
      {{ uploading ? t('UPLOADING') : t('ADD') }}
      <input
        type="file"
        class="hidden"
        multiple
        :accept="accept"
        @change="add"
      />
    </label>
    <p class="m-0 text-xs text-slate-500">{{ t('LIMITS') }}</p>
  </div>
</template>
