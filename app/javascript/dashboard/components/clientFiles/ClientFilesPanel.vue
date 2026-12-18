<!--
  Expediente del cliente (2026-12-10) — pestaña «Archivos» del caso, la organización y el contacto: todo lo del
  cliente en un solo lugar (lo que sube en su portal, los adjuntos de sus conversaciones, la bitácora de la orden,
  los reportes, los pagos, los vencimientos y lo que se sube aquí). Nada se copia: cada archivo sigue en su lugar.
  Se clasifica (Categoría), se mueve a otro caso del cliente, se marca «visible al cliente» (sale en «Mis
  documentos» de su portal) y se quita del expediente (lo subido aquí se borra: solo quien lo subió o el Administrador).
  Una de: caseTicketId · contactId · organizationId.
  2026-12-11: lo que se sube aquí va al Google Drive de la empresa («Subir a Drive», si el Administrador lo conectó;
  solo documentos e imágenes de hasta 10 MB) y también se agregan ligas («Agregar liga») o archivos que ya están en
  Drive («Buscar en Drive» dentro de «Agregar liga», si el servidor tiene el selector de Google). De esos solo se guarda
  la liga. «Nuevo»: crea un Google Doc, hoja de cálculo o presentación vacío en la carpeta del cliente o del caso y lo
  abre en otra pestaña. Diseño (2026-12-11): botones arriba, formulario en «Qué» y «Dónde va», filtros en una barra y
  cada archivo en un renglón con categoría, caso, «Lo ve el cliente / Interno» y abrir o borrar.
-->
<script>
import { useAlert } from 'dashboard/composables';
import ClientFilesAPI from 'dashboard/api/clientFiles';
import DriveConnectionAPI from 'dashboard/api/driveConnection';
import { pickFromDrive } from 'dashboard/helper/googleDrivePicker';

const NEW_KINDS = ['document', 'spreadsheet', 'presentation'];

const SOURCES = [
  'upload',
  'portal_upload',
  'portal_task',
  'conversation',
  'work_log',
  'task_report',
  'payment',
  'deadline',
  'link',
];

export default {
  name: 'ClientFilesPanel',
  props: {
    caseTicketId: { type: Number, default: null },
    contactId: { type: Number, default: null },
    organizationId: { type: Number, default: null },
  },
  emits: ['count'],
  data() {
    return {
      files: [],
      total: 0,
      categories: [],
      cases: [],
      canUpload: false,
      loading: true,
      page: 1,
      filters: { q: '', category_id: '', source: '', direction: '' },
      groupBy: this.caseTicketId ? 'source' : 'case',
      upload: null,
      saving: false,
      newMenu: false,
      drive: { connected: false, picker: false },
      rules: { max_mb: 10, accept: '' },
    };
  },
  computed: {
    target() {
      if (this.caseTicketId) return { case_ticket_id: this.caseTicketId };
      if (this.contactId) return { contact_id: this.contactId };
      return { organization_id: this.organizationId };
    },
    sources() {
      return SOURCES;
    },
    newKinds() {
      return NEW_KINDS;
    },
    formTitle() {
      if (!this.upload) return '';
      const { mode, kind } = this.upload;
      if (mode === 'new') return this.$t(`CLIENT_FILES.NEW.TITLE.${kind}`);
      if (mode === 'file') return this.$t('CLIENT_FILES.UPLOAD_MODAL.TITLE');
      return this.$t('CLIENT_FILES.LINK_TITLE');
    },
    formIcon() {
      const mode = this.upload && this.upload.mode;
      if (mode === 'file') return 'upload';
      if (mode === 'new') return 'document';
      return 'link';
    },
    groupOptions() {
      const keys = this.caseTicketId
        ? ['source', 'category', 'none']
        : ['case', 'source', 'category', 'none'];
      return keys.map(key => ({
        key,
        label: this.$t(`CLIENT_FILES.GROUP.${key}`),
      }));
    },
    filtered() {
      return Object.values(this.filters).some(value => value !== '');
    },
    groups() {
      if (this.groupBy === 'none')
        return [{ key: 'all', label: '', files: this.files }];
      const map = new Map();
      this.files.forEach(file => {
        const [key, label] = this.groupOf(file);
        if (!map.has(key)) map.set(key, { key, label, files: [] });
        map.get(key).files.push(file);
      });
      return [...map.values()];
    },
    hasMore() {
      return this.files.length < this.total;
    },
  },
  watch: {
    target: 'reload',
    'filters.category_id': 'reload',
    'filters.source': 'reload',
    'filters.direction': 'reload',
  },
  mounted() {
    this.reload();
  },
  methods: {
    groupOf(file) {
      if (this.groupBy === 'case') {
        return file.case
          ? [`c${file.case.id}`, `${file.case.folio} · ${file.case.title}`]
          : ['none', this.$t('CLIENT_FILES.NO_CASE')];
      }
      if (this.groupBy === 'category') {
        return file.category
          ? [`k${file.category.id}`, file.category.name]
          : ['none', this.$t('CLIENT_FILES.UNCLASSIFIED')];
      }
      return [file.source, this.$t(`CLIENT_FILES.SOURCE.${file.source}`)];
    },
    params(page) {
      const params = { ...this.target, page };
      Object.entries(this.filters).forEach(([key, value]) => {
        if (value !== '') params[key] = value;
      });
      return params;
    },
    async reload() {
      this.page = 1;
      await this.fetch(false);
    },
    async more() {
      this.page += 1;
      await this.fetch(true);
    },
    async fetch(append) {
      this.loading = true;
      try {
        const { data } = await ClientFilesAPI.list(this.params(this.page));
        this.files = append ? [...this.files, ...data.files] : data.files;
        this.total = data.total;
        this.categories = data.categories || [];
        this.cases = data.cases || [];
        this.canUpload = data.can_upload;
        if (data.drive) this.drive = data.drive;
        if (data.rules) this.rules = data.rules;
        if (!this.filtered) this.$emit('count', data.total);
      } catch {
        useAlert(this.$t('CLIENT_FILES.LOAD_ERROR'));
      } finally {
        this.loading = false;
      }
    },
    search() {
      this.reload();
    },
    when(file) {
      return new Date(file.occurred_at).toLocaleDateString('es-MX', {
        day: '2-digit',
        month: 'short',
        year: 'numeric',
      });
    },
    size(file) {
      const kb = file.byte_size / 1024;
      return kb > 1024
        ? `${(kb / 1024).toFixed(1)} MB`
        : `${Math.max(1, Math.round(kb))} KB`;
    },
    icon(file) {
      const type = file.content_type || '';
      const url = file.storage === 'local' ? '' : file.url || '';
      if (type.includes('google-apps.document') || url.includes('/document/'))
        return '📝';
      if (
        type.includes('google-apps.spreadsheet') ||
        url.includes('/spreadsheets/')
      )
        return '📊';
      if (file.storage === 'link' && !type) return '🔗';
      if (type.startsWith('image/')) return '🖼️';
      if (type.startsWith('video/')) return '🎬';
      if (type.startsWith('audio/')) return '🎧';
      if (type.includes('pdf')) return '📕';
      if (type.includes('sheet') || type.includes('excel')) return '📊';
      return '📄';
    },
    casePath(file) {
      return `/app/accounts/${this.$route.params.accountId}/tickets/${file.case.id}`;
    },
    conversationPath(file) {
      return `/app/accounts/${this.$route.params.accountId}/conversations/${file.conversation_id}`;
    },
    // mode: file (subir a Drive) · link (pegar una liga) · drive (lo que se eligió en el selector de Google) ·
    // new (crear un Doc, Sheet o Slides vacío; kind)
    startUpload(mode = 'file', docs = [], kind = 'document') {
      this.newMenu = false;
      this.upload = {
        mode,
        kind,
        file: null,
        url: '',
        name: '',
        docs,
        category_id: '',
        case_ticket_id: this.caseTicketId || '',
        visible_to_client: false,
      };
    },
    pick(event) {
      const [file] = event.target.files;
      // Se revisa aquí antes de mandarlo (y otra vez en el servidor): no se sube para nada lo que no se acepta.
      if (file && file.size > this.rules.max_mb * 1024 * 1024) {
        useAlert(
          this.$t('CLIENT_FILES.TOO_BIG', {
            mb: (file.size / 1024 / 1024).toFixed(1),
            max: this.rules.max_mb,
          })
        );
        event.target.value = '';
        this.upload.file = null;
        return;
      }
      this.upload.file = file;
    },
    async chooseFromDrive() {
      try {
        const { data } = await DriveConnectionAPI.pickerToken();
        const docs = await pickFromDrive({
          token: data.token,
          apiKey: data.api_key,
          appId: data.app_id,
          locale: this.$root.$i18n.locale,
        });
        if (!docs.length) return;
        if (!this.upload) this.startUpload('drive', docs);
        else Object.assign(this.upload, { mode: 'drive', docs });
      } catch (e) {
        useAlert(
          e.response?.data?.message || this.$t('CLIENT_FILES.SAVE_ERROR')
        );
      }
    },
    destination() {
      const { category_id, case_ticket_id, visible_to_client } = this.upload;
      const data = { category_id, visible_to_client };
      if (this.caseTicketId || case_ticket_id !== '')
        data.case_ticket_id = case_ticket_id || this.caseTicketId;
      else Object.assign(data, this.target);
      return data;
    },
    send() {
      const data = this.destination();
      const { mode, file, url, name, docs, kind } = this.upload;
      if (mode === 'link') return ClientFilesAPI.link({ ...data, url, name });
      if (mode === 'new')
        return ClientFilesAPI.link({ ...data, new_kind: kind, name });
      if (mode === 'drive')
        return Promise.all(
          docs.map(doc =>
            ClientFilesAPI.link({ ...data, drive_file_id: doc.id })
          )
        );
      return ClientFilesAPI.upload({ ...data, file });
    },
    async saveUpload() {
      if (this.upload.mode === 'file' && !this.upload.file) return;
      // El documento nuevo se abre en otra pestaña: se abre ya (antes de esperar) para que el navegador no la bloquee.
      const tab = this.upload.mode === 'new' ? window.open('', '_blank') : null;
      this.saving = true;
      try {
        const response = await this.send();
        const created = response && response.data && response.data.file;
        if (tab && created && created.url) tab.location.href = created.url;
        useAlert(
          this.upload.mode === 'new'
            ? this.$t('CLIENT_FILES.NEW.CREATED')
            : this.$t('CLIENT_FILES.UPLOADED')
        );
        this.upload = null;
        this.reload();
      } catch (e) {
        if (tab) tab.close();
        useAlert(
          e.response?.data?.message || this.$t('CLIENT_FILES.SAVE_ERROR')
        );
      } finally {
        this.saving = false;
      }
    },
    async change(file, data) {
      try {
        const { data: res } = await ClientFilesAPI.change(file.id, data);
        Object.assign(file, res.file);
      } catch (e) {
        useAlert(
          e.response?.data?.message || this.$t('CLIENT_FILES.SAVE_ERROR')
        );
      }
    },
    async remove(file) {
      const key = file.can_delete ? 'CONFIRM_DELETE' : 'CONFIRM_HIDE';
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.$t(`CLIENT_FILES.${key}`, { name: file.name })))
        return;
      try {
        await ClientFilesAPI.remove(file.id);
        this.files = this.files.filter(f => f.id !== file.id);
        this.total -= 1;
        this.$emit('count', this.total);
        useAlert(this.$t('CLIENT_FILES.REMOVED'));
      } catch (e) {
        useAlert(
          e.response?.data?.message || this.$t('CLIENT_FILES.SAVE_ERROR')
        );
      }
    },
  },
};
</script>

<template>
  <section class="flex flex-col gap-4" data-test="client-files">
    <header class="flex flex-wrap items-start justify-between gap-3">
      <div class="min-w-0">
        <h3
          class="flex items-center gap-2 m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
        >
          {{ $t('CLIENT_FILES.TITLE') }}
          <span
            class="px-2 text-xs font-medium rounded-full bg-slate-100 text-slate-600 dark:bg-slate-700 dark:text-slate-200"
          >
            {{ total }}
          </span>
        </h3>
        <p class="m-0 mt-0.5 text-xs text-slate-500 dark:text-slate-400">
          {{ $t('CLIENT_FILES.HINT_SHORT') }}
        </p>
      </div>
      <div v-if="canUpload && !upload" class="flex flex-wrap gap-2">
        <woot-button
          v-if="drive.connected"
          size="small"
          icon="upload"
          data-test="client-files-upload"
          @click="startUpload('file')"
        >
          {{ $t('CLIENT_FILES.UPLOAD') }}
        </woot-button>
        <div v-if="drive.connected" class="relative">
          <woot-button
            size="small"
            variant="smooth"
            icon="add"
            data-test="client-files-new"
            @click="newMenu = !newMenu"
          >
            {{ $t('CLIENT_FILES.NEW.BUTTON') }}
          </woot-button>
          <ul
            v-if="newMenu"
            class="absolute right-0 z-20 p-1 m-0 mt-1 list-none bg-white border rounded-lg shadow-lg w-52 border-slate-100 dark:bg-slate-800 dark:border-slate-700"
          >
            <li v-for="kind in newKinds" :key="kind">
              <button
                type="button"
                class="flex items-center w-full gap-2 px-3 py-2 text-sm text-left rounded hover:bg-slate-50 dark:hover:bg-slate-700"
                :data-test="`client-files-new-${kind}`"
                @click="startUpload('new', [], kind)"
              >
                <span>{{ $t(`CLIENT_FILES.NEW.ICON.${kind}`) }}</span>
                {{ $t(`CLIENT_FILES.NEW.KIND.${kind}`) }}
              </button>
            </li>
          </ul>
        </div>
        <woot-button
          size="small"
          variant="smooth"
          icon="link"
          data-test="client-files-link"
          @click="startUpload('link')"
        >
          {{ $t('CLIENT_FILES.ADD_LINK') }}
        </woot-button>
      </div>
    </header>

    <p
      v-if="canUpload && !drive.connected"
      class="p-2 m-0 text-xs rounded-lg bg-amber-50 text-amber-800 dark:bg-amber-900 dark:text-amber-100"
    >
      {{ $t('CLIENT_FILES.DRIVE_OFF') }}
    </p>

    <form
      v-if="upload"
      class="flex flex-col gap-4 p-4 bg-white border rounded-lg shadow-sm border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      data-test="client-files-form"
      @submit.prevent="saveUpload"
    >
      <h4
        class="flex items-center gap-2 m-0 text-sm font-semibold text-slate-800 dark:text-slate-100"
      >
        <fluent-icon :icon="formIcon" size="16" />
        {{ formTitle }}
      </h4>

      <div v-if="upload.mode === 'file'" class="flex flex-col gap-1 text-xs">
        <input
          type="file"
          class="!mb-0 text-sm"
          required
          :accept="rules.accept"
          @change="pick"
        />
        <span class="text-slate-500">
          {{ $t('CLIENT_FILES.UPLOAD_MODAL.RULES', { max: rules.max_mb }) }}
        </span>
      </div>

      <div
        v-else-if="upload.mode === 'link'"
        class="grid gap-3 md:grid-cols-[minmax(0,1fr)_14rem]"
      >
        <label class="flex flex-col gap-1 text-xs">
          {{ $t('CLIENT_FILES.UPLOAD_MODAL.URL') }}
          <div class="flex gap-2">
            <input
              v-model="upload.url"
              type="url"
              required
              class="!mb-0 flex-1"
              :placeholder="$t('CLIENT_FILES.UPLOAD_MODAL.URL_PLACEHOLDER')"
              data-test="client-files-url"
            />
            <woot-button
              v-if="drive.connected && drive.picker"
              type="button"
              size="small"
              variant="smooth"
              icon="search"
              data-test="client-files-pick"
              @click="chooseFromDrive"
            >
              {{ $t('CLIENT_FILES.PICK_DRIVE') }}
            </woot-button>
          </div>
          <span v-if="drive.connected && drive.picker" class="text-slate-500">
            {{ $t('CLIENT_FILES.PICK_HINT') }}
          </span>
        </label>
        <label class="flex flex-col gap-1 text-xs">
          {{ $t('CLIENT_FILES.UPLOAD_MODAL.NAME') }}
          <input v-model="upload.name" type="text" class="!mb-0" />
        </label>
      </div>

      <div
        v-else-if="upload.mode === 'drive'"
        class="flex flex-wrap items-center gap-2"
      >
        <span
          v-for="doc in upload.docs"
          :key="doc.id"
          class="px-2 py-1 text-sm rounded bg-slate-50 dark:bg-slate-700"
        >
          {{ doc.name }}
        </span>
        <button
          type="button"
          class="text-xs text-woot-600 hover:underline"
          @click="chooseFromDrive"
        >
          {{ $t('CLIENT_FILES.PICK_AGAIN') }}
        </button>
      </div>

      <div v-else class="flex flex-col gap-3">
        <div class="flex flex-wrap gap-2">
          <button
            v-for="kind in newKinds"
            :key="kind"
            type="button"
            class="flex items-center gap-1 px-3 py-1.5 text-sm border rounded-lg"
            :class="
              upload.kind === kind
                ? 'border-woot-500 bg-woot-50 text-woot-700 dark:bg-woot-900 dark:text-woot-100'
                : 'border-slate-200 text-slate-700 dark:border-slate-600 dark:text-slate-200'
            "
            @click="upload.kind = kind"
          >
            {{ $t(`CLIENT_FILES.NEW.ICON.${kind}`) }}
            {{ $t(`CLIENT_FILES.NEW.KIND.${kind}`) }}
          </button>
        </div>
        <label class="flex flex-col gap-1 text-xs">
          {{ $t('CLIENT_FILES.NEW.NAME') }}
          <input
            v-model="upload.name"
            type="text"
            class="!mb-0"
            :placeholder="$t(`CLIENT_FILES.NEW.PLACEHOLDER.${upload.kind}`)"
            data-test="client-files-new-name"
          />
        </label>
        <span class="text-xs text-slate-500">
          {{
            caseTicketId || upload.case_ticket_id
              ? $t('CLIENT_FILES.NEW.WHERE_CASE')
              : $t('CLIENT_FILES.NEW.WHERE_CLIENT')
          }}
        </span>
      </div>

      <fieldset
        class="grid gap-3 p-0 pt-3 m-0 border-0 border-t border-slate-100 md:grid-cols-3 dark:border-slate-700"
      >
        <label class="flex flex-col gap-1 text-xs">
          {{ $t('CLIENT_FILES.CATEGORY') }}
          <select v-model="upload.category_id" class="!mb-0">
            <option value="">{{ $t('CLIENT_FILES.UNCLASSIFIED') }}</option>
            <option v-for="c in categories" :key="c.id" :value="c.id">
              {{ c.name }}
            </option>
          </select>
        </label>
        <label v-if="!caseTicketId" class="flex flex-col gap-1 text-xs">
          {{ $t('CLIENT_FILES.UPLOAD_MODAL.CASE') }}
          <select v-model="upload.case_ticket_id" class="!mb-0">
            <option value="">{{ $t('CLIENT_FILES.NO_CASE') }}</option>
            <option v-for="c in cases" :key="c.id" :value="c.id">
              {{ c.folio }} · {{ c.title }}
            </option>
          </select>
        </label>
        <label class="flex items-center gap-2 text-sm md:pt-5">
          <input
            v-model="upload.visible_to_client"
            type="checkbox"
            class="!mb-0"
          />
          {{ $t('CLIENT_FILES.VISIBLE') }}
        </label>
      </fieldset>

      <div class="flex justify-end gap-2">
        <woot-button
          size="small"
          variant="clear"
          color-scheme="secondary"
          type="button"
          @click="upload = null"
        >
          {{ $t('CLIENT_FILES.UPLOAD_MODAL.CANCEL') }}
        </woot-button>
        <woot-button size="small" :is-loading="saving">
          {{
            upload.mode === 'new'
              ? $t('CLIENT_FILES.NEW.SAVE')
              : $t('CLIENT_FILES.UPLOAD_MODAL.SAVE')
          }}
        </woot-button>
      </div>
    </form>

    <div
      class="flex flex-wrap items-center gap-2 p-2 rounded-lg bg-slate-25 dark:bg-slate-800"
    >
      <div class="relative flex-1 min-w-[12rem]">
        <fluent-icon
          icon="search"
          size="14"
          class="absolute -translate-y-1/2 pointer-events-none left-2 top-1/2 text-slate-400"
        />
        <input
          v-model="filters.q"
          type="search"
          class="!mb-0 !pl-7 !h-9 w-full"
          :placeholder="$t('CLIENT_FILES.SEARCH')"
          @keyup.enter="search"
          @search="search"
        />
      </div>
      <select
        v-model="filters.category_id"
        class="!mb-0 !w-auto !h-9 !py-0 text-sm"
      >
        <option value="">
          {{ $t('CLIENT_FILES.FILTER.CATEGORY') }}:
          {{ $t('CLIENT_FILES.FILTER.ALL') }}
        </option>
        <option value="none">{{ $t('CLIENT_FILES.UNCLASSIFIED') }}</option>
        <option v-for="c in categories" :key="c.id" :value="c.id">
          {{ c.name }}
        </option>
      </select>
      <select v-model="filters.source" class="!mb-0 !w-auto !h-9 !py-0 text-sm">
        <option value="">
          {{ $t('CLIENT_FILES.FILTER.SOURCE') }}:
          {{ $t('CLIENT_FILES.FILTER.ALL') }}
        </option>
        <option v-for="s in sources" :key="s" :value="s">
          {{ $t(`CLIENT_FILES.SOURCE.${s}`) }}
        </option>
      </select>
      <select
        v-model="filters.direction"
        class="!mb-0 !w-auto !h-9 !py-0 text-sm"
      >
        <option value="">
          {{ $t('CLIENT_FILES.FILTER.DIRECTION') }}:
          {{ $t('CLIENT_FILES.FILTER.ALL') }}
        </option>
        <option value="client">
          {{ $t('CLIENT_FILES.DIRECTION.client') }}
        </option>
        <option value="team">{{ $t('CLIENT_FILES.DIRECTION.team') }}</option>
      </select>
      <select
        v-model="groupBy"
        class="!mb-0 !w-auto !h-9 !py-0 text-sm"
        :title="$t('CLIENT_FILES.GROUP_BY')"
        data-test="client-files-group"
      >
        <option v-for="g in groupOptions" :key="g.key" :value="g.key">
          {{ $t('CLIENT_FILES.GROUP_BY') }}: {{ g.label }}
        </option>
      </select>
    </div>

    <p
      v-if="!loading && !files.length"
      class="py-6 m-0 text-sm text-center text-slate-500"
    >
      {{
        filtered ? $t('CLIENT_FILES.EMPTY_FILTERED') : $t('CLIENT_FILES.EMPTY')
      }}
    </p>

    <div v-for="group in groups" :key="group.key" class="flex flex-col gap-2">
      <h4
        v-if="group.label"
        class="m-0 mt-1 text-xs font-semibold tracking-wide uppercase text-slate-500"
      >
        {{ group.label }}
        <span class="font-normal">({{ group.files.length }})</span>
      </h4>
      <article
        v-for="file in group.files"
        :key="file.id"
        class="grid items-center gap-x-3 gap-y-2 px-3 py-2.5 bg-white border rounded-lg grid-cols-[auto_minmax(0,1fr)] border-slate-100 hover:border-woot-200 dark:bg-slate-800 dark:border-slate-700"
        data-test="client-file"
      >
        <a
          :href="file.view_url"
          target="_blank"
          rel="noopener noreferrer"
          class="flex items-center justify-center w-10 h-10 overflow-hidden rounded bg-slate-50 dark:bg-slate-700"
        >
          <img
            v-if="file.thumb_url"
            :src="file.thumb_url"
            :alt="file.name"
            class="object-cover w-10 h-10"
          />
          <span v-else class="text-xl">{{ icon(file) }}</span>
        </a>
        <div class="flex flex-col min-w-0">
          <a
            :href="file.view_url"
            target="_blank"
            rel="noopener noreferrer"
            class="text-sm font-medium truncate text-slate-800 dark:text-slate-100 hover:text-woot-600 hover:underline"
            :title="file.name"
          >
            {{ file.name }}
          </a>
          <span
            class="flex flex-wrap items-center text-xs gap-x-1 text-slate-500"
          >
            <span>{{ when(file) }}</span>
            <span v-if="file.byte_size">· {{ size(file) }}</span>
            <span>· {{ $t(`CLIENT_FILES.SOURCE.${file.source}`) }}</span>
            <span v-if="file.by">
              · {{ $t('CLIENT_FILES.BY', { name: file.by }) }}
            </span>
            <router-link
              v-if="file.case && groupBy !== 'case' && !caseTicketId"
              :to="casePath(file)"
              class="hover:underline"
            >
              · {{ file.case.folio }}
            </router-link>
            <router-link
              v-if="file.conversation_id"
              :to="conversationPath(file)"
              class="hover:underline"
            >
              · {{ $t('CLIENT_FILES.OPEN_CONVERSATION') }}
            </router-link>
            <span
              v-if="file.storage !== 'local'"
              class="px-1.5 ml-1 rounded bg-woot-50 text-woot-800 dark:bg-woot-900 dark:text-woot-100"
            >
              {{ $t(`CLIENT_FILES.STORAGE.${file.storage}`) }}
            </span>
            <span
              v-if="file.direction === 'client'"
              class="px-1.5 rounded bg-amber-50 text-amber-800 dark:bg-amber-900 dark:text-amber-100"
            >
              {{ $t('CLIENT_FILES.DIRECTION.client') }}
            </span>
          </span>
        </div>
        <div class="flex flex-wrap items-center col-start-2 gap-1.5">
          <select
            :value="file.category ? file.category.id : ''"
            class="!mb-0 !w-36 !h-8 !py-0 !text-xs"
            :disabled="!canUpload"
            :title="$t('CLIENT_FILES.CATEGORY')"
            @change="change(file, { category_id: $event.target.value })"
          >
            <option value="">{{ $t('CLIENT_FILES.UNCLASSIFIED') }}</option>
            <option v-for="c in categories" :key="c.id" :value="c.id">
              {{ c.name }}
            </option>
          </select>
          <select
            v-if="cases.length > 1 || !file.case"
            :value="file.case ? file.case.id : ''"
            class="!mb-0 !w-32 !h-8 !py-0 !text-xs"
            :disabled="!canUpload"
            :title="$t('CLIENT_FILES.MOVE')"
            @change="change(file, { case_ticket_id: $event.target.value })"
          >
            <option value="">{{ $t('CLIENT_FILES.NO_CASE') }}</option>
            <option v-for="c in cases" :key="c.id" :value="c.id">
              {{ c.folio }}
            </option>
          </select>
          <button
            type="button"
            class="flex items-center h-8 gap-1 px-2 text-xs border rounded-md disabled:opacity-60"
            :class="
              file.visible_to_client
                ? 'border-green-200 bg-green-50 text-green-800 dark:bg-green-900 dark:text-green-100'
                : 'border-slate-200 text-slate-600 dark:border-slate-600 dark:text-slate-300'
            "
            :title="$t('CLIENT_FILES.VISIBLE')"
            :disabled="!canUpload || file.direction === 'client'"
            data-test="client-file-visible"
            @click="
              change(file, { visible_to_client: !file.visible_to_client })
            "
          >
            <fluent-icon
              :icon="file.visible_to_client ? 'eye-show' : 'eye-hide'"
              size="14"
            />
            {{
              file.visible_to_client
                ? $t('CLIENT_FILES.VISIBLE_SHORT')
                : $t('CLIENT_FILES.INTERNAL')
            }}
          </button>
          <a
            :href="file.url"
            :target="file.storage === 'local' ? null : '_blank'"
            rel="noopener noreferrer"
            class="flex items-center justify-center w-8 h-8 rounded-md text-slate-600 hover:bg-slate-50 hover:text-woot-600 dark:text-slate-300 dark:hover:bg-slate-700"
            :title="
              file.storage === 'local'
                ? $t('CLIENT_FILES.DOWNLOAD')
                : $t('CLIENT_FILES.OPEN')
            "
          >
            <fluent-icon
              :icon="file.storage === 'local' ? 'arrow-download' : 'open'"
              size="16"
            />
          </a>
          <button
            v-if="canUpload"
            type="button"
            class="flex items-center justify-center w-8 h-8 rounded-md text-slate-500 hover:bg-red-50 hover:text-red-600 dark:hover:bg-slate-700"
            :title="
              file.can_delete
                ? $t('CLIENT_FILES.DELETE')
                : $t('CLIENT_FILES.HIDE')
            "
            data-test="client-file-remove"
            @click="remove(file)"
          >
            <fluent-icon icon="delete" size="18" />
          </button>
        </div>
      </article>
    </div>

    <woot-button
      v-if="hasMore"
      size="small"
      variant="smooth"
      class="self-center"
      :is-loading="loading"
      @click="more"
    >
      {{ $t('CLIENT_FILES.MORE') }}
    </woot-button>
  </section>
</template>
