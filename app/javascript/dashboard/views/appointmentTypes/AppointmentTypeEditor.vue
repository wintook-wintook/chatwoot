<!--
  Plan-Agenda-Citas — el editor de un tipo de cita: lo básico (duración, modalidad, quién atiende y cómo se reparte, si el
  cliente elige, recordatorio y política) y, con «Agenda avanzada», reglas, anticipo, recursos y la página de reservas.
  «Probar horarios» pide los horarios libres con estas reglas (ya guardadas).
  2026-12-15: videollamada — «Liga de la videollamada»: Google Meet por cita (de inicio) o siempre la misma liga
  (rules.video_link / video_url, Booking::VideoLink); avisa quién atiende sin Google conectado.
-->
<script>
/* eslint-disable vue/no-mutating-props -- edita la copia que le pasa AppointmentTypes */
import QRCode from 'qrcode';
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import AppointmentTypesAPI from 'dashboard/api/appointmentTypes';
import CatalogItemsAPI from 'dashboard/api/catalogItems';
import ServicePicker from './ServicePicker.vue';

const clone = value => JSON.parse(JSON.stringify(value));
const RULES = [
  ['buffer_before', 'BUFFER_BEFORE'],
  ['buffer_after', 'BUFFER_AFTER'],
  ['min_notice_minutes', 'MIN_NOTICE'],
  ['max_days_ahead', 'MAX_DAYS'],
  ['max_per_day', 'MAX_PER_DAY'],
  ['slot_step_minutes', 'STEP'],
];

export default {
  name: 'AppointmentTypeEditor',
  components: { ServicePicker },
  props: {
    type: { type: Object, required: true },
    pro: { type: Boolean, default: false },
    resources: { type: Array, default: () => [] },
    canEdit: { type: Boolean, default: false },
    // Quién tiene Google conectado (la liga de Meet sale de su calendario).
    googleUserIds: { type: Array, default: () => [] },
  },
  emits: ['close', 'saved'],
  data() {
    const draft = clone(this.type);
    draft.rules = draft.rules || {};
    draft.deposit = draft.deposit || { on: false };
    draft.reminder = draft.reminder || { on: true, hours_before: 24 };
    // Videollamada de antes con la liga en «Lugar o liga»: pasa a la liga de respaldo (ese campo ya no sale).
    if (
      draft.modality === 'video' &&
      !draft.rules.video_url &&
      /^https?:\/\/\S+$/.test(draft.location || '')
    )
      draft.rules.video_url = draft.location;
    return {
      draft,
      ruleFields: RULES,
      services: [],
      slots: null,
      qr: '',
      saving: false,
      modalities: ['in_person', 'call', 'video', 'on_site'],
      assignments: ['any', 'round_robin', 'fixed'],
    };
  },
  computed: {
    ...mapGetters({ users: 'agents/getAgents' }),
    isVideo() {
      return this.draft.modality === 'video';
    },
    videoLink() {
      return this.draft.rules.video_link || 'meet';
    },
    // Quienes atienden este tipo sin Google conectado: sus citas no llevan liga de Meet.
    hostsWithoutGoogle() {
      return (this.draft.hosts || [])
        .filter(h => !this.googleUserIds.includes(h.user_id))
        .map(h => (this.users.find(u => u.id === h.user_id) || {}).name)
        .filter(Boolean);
    },
    publicUrl() {
      return this.draft.public_path
        ? `${window.location.origin}${this.draft.public_path}`
        : '';
    },
  },
  watch: {
    // Al guardar por primera vez llega su liga: el QR sale sin cerrar y volver a abrir.
    publicUrl: 'makeQr',
  },
  mounted() {
    this.loadServices();
    this.makeQr();
  },
  methods: {
    setVideo(changes) {
      this.draft.rules = { ...this.draft.rules, ...changes };
    },
    minutesText(n) {
      return `${n} min`;
    },
    t(key, params) {
      return this.$t(`APPOINTMENT_TYPES.${key}`, params);
    },
    async makeQr() {
      if (this.publicUrl)
        this.qr = await QRCode.toDataURL(this.publicUrl, { width: 300 });
    },
    // Solo los servicios que ya tiene el tipo (de 50 en 50, lo que da el catálogo por página).
    async loadServices() {
      const ids = this.draft.catalog_item_ids;
      const chunks = [];
      for (let i = 0; i < ids.length; i += 50)
        chunks.push(ids.slice(i, i + 50));
      try {
        const pages = await Promise.all(
          chunks.map(chunk =>
            CatalogItemsAPI.search({ ids: chunk.join(','), active: 'all' })
          )
        );
        this.services = pages.flatMap(({ data }) => data.catalog_items || []);
      } catch {
        this.services = [];
      }
    },
    addService(item) {
      if (this.draft.catalog_item_ids.includes(item.id)) return;
      this.services.push(item);
      this.draft.catalog_item_ids.push(item.id);
    },
    removeService(id) {
      this.toggleId(this.draft.catalog_item_ids, id);
      this.draft.hosts.forEach(h => {
        const index = h.catalog_item_ids.indexOf(id);
        if (index > -1) h.catalog_item_ids.splice(index, 1);
      });
    },
    service(id) {
      return this.services.find(s => s.id === id) || { id, name: '' };
    },
    userName(id) {
      const user = this.users.find(u => u.id === id);
      return user ? user.name : '';
    },
    serviceName(id) {
      const item = this.services.find(s => s.id === id);
      return item ? item.name : '';
    },
    host(userId) {
      return this.draft.hosts.find(h => h.user_id === userId);
    },
    toggleHost(userId) {
      const index = this.draft.hosts.findIndex(h => h.user_id === userId);
      if (index > -1) this.draft.hosts.splice(index, 1);
      else
        this.draft.hosts.push({
          user_id: userId,
          weight: 1,
          catalog_item_ids: [],
        });
    },
    toggleId(list, id) {
      const index = list.indexOf(id);
      if (index > -1) list.splice(index, 1);
      else list.push(id);
    },
    async save() {
      this.saving = true;
      try {
        const payload = { ...this.draft };
        const { data } = this.draft.id
          ? await AppointmentTypesAPI.update(this.draft.id, payload)
          : await AppointmentTypesAPI.create(payload);
        this.draft = { ...this.draft, ...data.appointment_type };
        useAlert(this.t('SAVED'));
        this.$emit('saved');
      } catch (error) {
        useAlert(
          (error && error.response && error.response.data.error) ||
            this.t('ERROR')
        );
      } finally {
        this.saving = false;
      }
    },
    async trySlots() {
      if (!this.draft.id) return;
      const { data } = await AppointmentTypesAPI.slots(this.draft.id, {});
      this.slots = data.slots;
    },
    slotText(slot) {
      const at = new Date(slot.starts_at).toLocaleString(undefined, {
        weekday: 'short',
        day: 'numeric',
        month: 'short',
        hour: '2-digit',
        minute: '2-digit',
      });
      return `${at} · ${this.t('TRY.WITH', { name: slot.user_name })}`;
    },
    async copyLink() {
      await copyTextToClipboard(this.publicUrl);
      useAlert(this.t('PUBLIC.COPIED'));
    },
  },
};
</script>

<template>
  <div
    class="fixed inset-0 z-50 flex justify-end bg-slate-900/40"
    @click.self="$emit('close')"
  >
    <div
      class="flex flex-col w-full h-full max-w-3xl bg-white shadow-xl dark:bg-slate-900"
    >
      <header
        class="flex items-center justify-between gap-3 p-4 border-b border-slate-100 dark:border-slate-700"
      >
        <input
          v-model="draft.name"
          type="text"
          class="!mb-0 text-lg font-semibold"
          :placeholder="t('FIELDS.NAME')"
          :disabled="!canEdit"
        />
        <label class="flex items-center flex-shrink-0 gap-2 text-sm">
          <input v-model="draft.active" type="checkbox" />
          {{ t('FIELDS.ACTIVE') }}
        </label>
        <woot-button variant="clear" @click="$emit('close')">
          {{ t('CLOSE') }}
        </woot-button>
      </header>

      <!-- 2026-12-09: en bloques, de lo más usado a lo menos. Los de Agenda avanzada llevan su etiqueta. -->
      <div class="flex flex-col flex-1 gap-4 p-4 overflow-y-auto">
        <!-- 1. La cita -->
        <section
          class="flex flex-col gap-3 p-3 border rounded-lg border-slate-100 dark:border-slate-700"
        >
          <h3 class="m-0 text-sm font-semibold">
            {{ t('BLOCKS.APPOINTMENT') }}
          </h3>
          <label class="text-sm">
            {{ t('FIELDS.DESCRIPTION') }}
            <input v-model="draft.description" type="text" class="!mb-0" />
          </label>
          <div class="grid gap-3 sm:grid-cols-3">
            <label class="text-sm">
              {{ t('FIELDS.MODALITY') }}
              <select v-model="draft.modality" class="!mb-0">
                <option v-for="m in modalities" :key="m" :value="m">
                  {{ t(`MODALITIES.${m}`) }}
                </option>
              </select>
            </label>
            <label
              v-if="!['call', 'video'].includes(draft.modality)"
              class="text-sm"
            >
              {{ t('FIELDS.LOCATION') }}
              <input v-model="draft.location" type="text" class="!mb-0" />
            </label>
            <label class="text-sm">
              {{ t('FIELDS.COLOR') }}
              <input v-model="draft.color" type="color" class="!mb-0 h-9" />
            </label>
          </div>
          <!-- Videollamada: de dónde sale su liga (Booking::VideoLink) -->
          <div
            v-if="isVideo"
            class="flex flex-col gap-2 text-sm"
            data-test="video-link"
          >
            <span class="font-medium">{{ t('VIDEO.TITLE') }}</span>
            <label
              v-for="mode in ['meet', 'fixed']"
              :key="mode"
              class="flex items-start gap-2 mb-0"
            >
              <input
                type="radio"
                class="!m-0 mt-1"
                :checked="videoLink === mode"
                :data-test="`video-link-${mode}`"
                @change="setVideo({ video_link: mode })"
              />
              <span>
                {{ t(`VIDEO.${mode.toUpperCase()}`) }}
                <span class="block text-xs text-slate-500">
                  {{ t(`VIDEO.${mode.toUpperCase()}_HINT`) }}
                </span>
              </span>
            </label>
            <label class="flex flex-col gap-1 mb-0">
              <span class="text-xs text-slate-600">
                {{ videoLink === 'fixed' ? t('VIDEO.URL') : t('VIDEO.BACKUP') }}
              </span>
              <input
                :value="draft.rules.video_url || ''"
                type="url"
                maxlength="500"
                class="!mb-0"
                :placeholder="t('VIDEO.PLACEHOLDER')"
                data-test="video-url"
                @input="setVideo({ video_url: $event.target.value.trim() })"
              />
            </label>
            <p
              v-if="videoLink === 'fixed' && !draft.rules.video_url"
              class="m-0 text-xs text-amber-700"
            >
              {{ t('VIDEO.URL_MISSING') }}
            </p>
            <p
              v-if="videoLink === 'meet' && hostsWithoutGoogle.length"
              class="m-0 text-xs text-amber-700"
              data-test="video-no-google"
            >
              {{
                t(
                  draft.rules.video_url
                    ? 'VIDEO.NO_GOOGLE_BACKUP'
                    : 'VIDEO.NO_GOOGLE',
                  { names: hostsWithoutGoogle.join(', ') }
                )
              }}
            </p>
          </div>
        </section>

        <!-- 2. Duración y servicios (van juntos: «según los servicios» toma la duración de cada uno) -->
        <section
          class="flex flex-col gap-3 p-3 border rounded-lg border-slate-100 dark:border-slate-700"
        >
          <h3 class="m-0 text-sm font-semibold">
            {{ t('BLOCKS.DURATION') }}
          </h3>
          <div class="grid gap-3 sm:grid-cols-2">
            <label class="text-sm">
              {{ t('FIELDS.DURATION_MODE') }}
              <select v-model="draft.duration_mode" class="!mb-0">
                <option v-for="m in ['fixed', 'services']" :key="m" :value="m">
                  {{ t(`DURATION_MODES.${m}`) }}
                </option>
              </select>
            </label>
            <label v-if="draft.duration_mode === 'fixed'" class="text-sm">
              {{ t('FIELDS.MINUTES') }}
              <input
                v-model.number="draft.minutes"
                type="number"
                min="5"
                class="!mb-0"
              />
            </label>
          </div>
          <span class="text-xs font-medium text-slate-600 dark:text-slate-300">
            {{ t('FIELDS.SERVICES') }}
          </span>
          <ul
            v-if="draft.catalog_item_ids.length"
            class="m-0 p-0 list-none flex flex-col gap-1"
          >
            <li
              v-for="id in draft.catalog_item_ids"
              :key="id"
              class="flex items-center gap-2 px-2 py-1 text-sm border rounded-md border-slate-100 dark:border-slate-700"
            >
              <span
                class="flex-1 min-w-0 truncate text-slate-800 dark:text-slate-100"
              >
                {{ service(id).name }}
              </span>
              <span
                v-if="service(id).duration_minutes"
                class="text-xs text-slate-500"
              >
                {{ minutesText(service(id).duration_minutes) }}
              </span>
              <span
                v-else-if="draft.duration_mode === 'services'"
                class="text-xs text-amber-700"
              >
                {{ t('FIELDS.NO_DURATION') }}
              </span>
              <woot-button
                v-if="canEdit"
                size="tiny"
                variant="clear"
                color-scheme="secondary"
                icon="dismiss"
                type="button"
                @click="removeService(id)"
              />
            </li>
          </ul>
          <p v-else class="m-0 text-xs text-slate-500">
            {{ t('FIELDS.SERVICES_EMPTY') }}
          </p>
          <ServicePicker
            v-if="canEdit"
            :exclude="draft.catalog_item_ids"
            :placeholder="t('FIELDS.SERVICES_SEARCH')"
            :empty-text="t('FIELDS.SERVICES_NONE')"
            @pick="addService"
          />
        </section>

        <!-- 3. Quién atiende -->
        <section
          class="flex flex-col gap-3 p-3 border rounded-lg border-slate-100 dark:border-slate-700"
        >
          <h3 class="m-0 text-sm font-semibold">
            {{ t('FIELDS.HOSTS') }}
          </h3>
          <!-- Las personas como fichas (un renglón); el peso y los servicios por persona, plegados -->
          <div class="flex flex-wrap gap-2" data-test="appointment-hosts">
            <button
              v-for="user in users"
              :key="user.id"
              type="button"
              class="px-3 py-1 text-sm border rounded-full"
              :class="
                host(user.id)
                  ? 'bg-woot-500 text-white border-woot-500'
                  : 'border-slate-200 text-slate-700 dark:text-slate-200'
              "
              @click="toggleHost(user.id)"
            >
              {{ user.name }}
            </button>
          </div>
          <div class="grid items-end gap-3 sm:grid-cols-2">
            <label class="text-sm">
              {{ t('FIELDS.ASSIGNMENT') }}
              <select v-model="draft.assignment" class="!mb-0">
                <option v-for="a in assignments" :key="a" :value="a">
                  {{ t(`ASSIGNMENTS.${a}`) }}
                </option>
              </select>
            </label>
            <label class="flex items-center gap-2 pb-2 text-sm">
              <input v-model="draft.customer_chooses" type="checkbox" />
              {{ t('FIELDS.CUSTOMER_CHOOSES') }}
            </label>
          </div>
          <details v-if="pro && draft.hosts.length" class="text-sm">
            <summary class="cursor-pointer text-slate-600 dark:text-slate-300">
              {{ t('FIELDS.HOST_DETAILS') }}
            </summary>
            <div class="flex flex-col gap-2 mt-2">
              <div
                v-for="row in draft.hosts"
                :key="row.user_id"
                class="flex flex-wrap items-center gap-2"
              >
                <span class="w-28 truncate">{{ userName(row.user_id) }}</span>
                <label class="flex items-center gap-1 text-xs">
                  {{ t('FIELDS.WEIGHT') }}
                  <input
                    v-model.number="row.weight"
                    type="number"
                    min="1"
                    max="10"
                    class="!mb-0 !w-14"
                  />
                </label>
                <button
                  v-for="id in draft.catalog_item_ids"
                  :key="id"
                  type="button"
                  class="px-2 text-[11px] border rounded-full"
                  :class="
                    row.catalog_item_ids.includes(id)
                      ? 'bg-slate-700 text-white'
                      : 'border-slate-200'
                  "
                  :title="t('FIELDS.HOST_SERVICES')"
                  @click="toggleId(row.catalog_item_ids, id)"
                >
                  {{ serviceName(id) }}
                </button>
              </div>
            </div>
          </details>
        </section>

        <!-- 4. Cuándo se puede reservar (Agenda avanzada) -->
        <section
          class="flex flex-col gap-3 p-3 border rounded-lg border-slate-100 dark:border-slate-700"
        >
          <h3 class="m-0 text-sm font-semibold">
            {{ t('BLOCKS.WHEN') }}
            <span class="ml-1 text-[10px] font-normal uppercase text-slate-400">
              {{ t('PRO') }}
            </span>
          </h3>
          <p v-if="!pro" class="m-0 text-xs text-slate-500">
            {{ t('PRO_HINT') }}
          </p>
          <template v-else>
            <div class="grid gap-3 sm:grid-cols-2">
              <label
                v-for="[key, label] in ruleFields"
                :key="key"
                class="text-xs"
              >
                {{ t(`RULES.${label}`) }}
                <input
                  v-model.number="draft.rules[key]"
                  type="number"
                  min="0"
                  class="!mb-0"
                />
                <span class="block mt-0.5 text-[11px] text-slate-500">
                  {{ t(`RULES_HELP.${label}`) }}
                </span>
              </label>
            </div>
            <div v-if="resources.length" class="flex flex-wrap gap-1 text-sm">
              <span class="w-full text-xs">{{ t('RESOURCES_FIELD') }}</span>
              <button
                v-for="r in resources"
                :key="r.id"
                type="button"
                class="px-2 py-1 text-xs border rounded-full"
                :class="
                  draft.resource_ids.includes(r.id)
                    ? 'bg-woot-500 text-white border-woot-500'
                    : 'border-slate-200'
                "
                @click="toggleId(draft.resource_ids, r.id)"
              >
                {{ r.name }}
              </button>
            </div>
          </template>
        </section>

        <!-- 5. Antes y después de la cita: este tipo es el dueño de los avisos (el agente no manda los suyos) -->
        <section
          class="flex flex-col gap-3 p-3 border rounded-lg border-slate-100 dark:border-slate-700"
        >
          <h3 class="m-0 text-sm font-semibold">
            {{ t('BLOCKS.AROUND') }}
          </h3>
          <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
            {{ t('BLOCKS.AROUND_HINT') }}
          </p>
          <div class="grid gap-3 sm:grid-cols-2">
            <div class="flex flex-col gap-2 text-sm">
              <template v-if="pro">
                <label class="flex items-center gap-2">
                  <input v-model="draft.rules.confirm" type="checkbox" />
                  {{ t('RULES.CONFIRM') }}
                </label>
                <label class="flex items-center gap-2">
                  <input v-model="draft.rules.no_show_offer" type="checkbox" />
                  {{ t('RULES.NO_SHOW') }}
                </label>
              </template>
              <label class="flex flex-wrap items-center gap-2">
                <input v-model="draft.reminder.on" type="checkbox" />
                {{ t('FIELDS.REMINDER') }}
                <input
                  v-model.number="draft.reminder.hours_before"
                  type="number"
                  min="1"
                  class="!mb-0 !w-14"
                />
                {{ t('FIELDS.REMINDER_HOURS') }}
              </label>
            </div>
            <label class="text-sm">
              {{ t('FIELDS.POLICY') }}
              <textarea v-model="draft.policy" rows="3" class="!mb-0" />
            </label>
          </div>
        </section>

        <!-- 6. Anticipo (Agenda avanzada) -->
        <section
          class="flex flex-col gap-3 p-3 border rounded-lg border-slate-100 dark:border-slate-700"
        >
          <h3 class="m-0 text-sm font-semibold">
            {{ t('DEPOSIT.TITLE') }}
            <span class="ml-1 text-[10px] font-normal uppercase text-slate-400">
              {{ t('PRO') }}
            </span>
          </h3>
          <p v-if="!pro" class="m-0 text-xs text-slate-500">
            {{ t('PRO_HINT') }}
          </p>
          <template v-else>
            <label class="flex items-center gap-2 text-sm">
              <input v-model="draft.deposit.on" type="checkbox" />
              {{ t('DEPOSIT.ON') }}
            </label>
            <div v-if="draft.deposit.on" class="grid gap-2 sm:grid-cols-2">
              <label class="text-xs">
                {{ t('DEPOSIT.MODE') }}
                <select v-model="draft.deposit.mode" class="!mb-0">
                  <option
                    v-for="m in ['amount', 'percent']"
                    :key="m"
                    :value="m"
                  >
                    {{ t(`DEPOSIT.MODES.${m}`) }}
                  </option>
                </select>
              </label>
              <label class="text-xs">
                {{ t('DEPOSIT.VALUE') }}
                <input
                  v-model.number="draft.deposit.value"
                  type="number"
                  min="0"
                  class="!mb-0"
                />
              </label>
              <label class="text-xs sm:col-span-2">
                {{ t('DEPOSIT.URL') }}
                <input
                  v-model="draft.deposit.payment_url"
                  type="text"
                  class="!mb-0"
                />
              </label>
              <label class="text-xs sm:col-span-2">
                {{ t('DEPOSIT.INSTRUCTIONS') }}
                <input
                  v-model="draft.deposit.instructions"
                  type="text"
                  class="!mb-0"
                />
              </label>
              <label class="text-xs">
                {{ t('DEPOSIT.HOLD') }}
                <input
                  v-model.number="draft.deposit.hold_hours"
                  type="number"
                  min="1"
                  class="!mb-0"
                />
              </label>
            </div>
          </template>
        </section>

        <!-- 7. Página de reservas (Agenda avanzada): a la vista, ya no al fondo -->
        <section
          class="flex flex-col gap-3 p-3 border rounded-lg border-slate-100 dark:border-slate-700"
        >
          <h3 class="m-0 text-sm font-semibold">
            {{ t('PUBLIC.TITLE') }}
            <span class="ml-1 text-[10px] font-normal uppercase text-slate-400">
              {{ t('PRO') }}
            </span>
          </h3>
          <p v-if="!pro" class="m-0 text-xs text-slate-500">
            {{ t('PRO_HINT') }}
          </p>
          <template v-else>
            <label class="flex items-center gap-2 text-sm">
              <input v-model="draft.public" type="checkbox" />
              {{ t('PUBLIC.ON') }}
            </label>
            <!-- La liga solo sirve con el tipo GUARDADO como público (2026-12-09: se mostraba al marcar la casilla,
                 antes de guardar, y la página decía que no existe). -->
            <p
              v-if="draft.public !== type.public"
              class="m-0 text-xs text-amber-700 dark:text-amber-300"
              data-test="booking-public-unsaved"
            >
              {{
                draft.public ? t('PUBLIC.SAVE_TO_ON') : t('PUBLIC.SAVE_TO_OFF')
              }}
            </p>
            <div
              v-if="draft.public && type.public && publicUrl"
              class="flex flex-col gap-2"
            >
              <code class="p-2 text-xs break-all rounded bg-slate-50">
                {{ publicUrl }}
              </code>
              <div class="flex gap-2">
                <woot-button size="small" icon="copy" @click="copyLink">
                  {{ t('PUBLIC.COPY') }}
                </woot-button>
                <a
                  v-if="qr"
                  :href="qr"
                  :download="`reservas-${draft.id}.png`"
                  class="px-3 py-1 text-sm border rounded-md border-slate-200"
                >
                  {{ t('PUBLIC.DOWNLOAD') }}
                </a>
              </div>
            </div>
          </template>
        </section>

        <!-- Probar -->
        <section v-if="draft.id" class="flex flex-col gap-2">
          <h3 class="m-0 text-sm font-semibold">{{ t('TRY.TITLE') }}</h3>
          <woot-button
            size="small"
            variant="smooth"
            class="self-start"
            @click="trySlots"
          >
            {{ t('TRY.BUTTON') }}
          </woot-button>
          <p v-if="slots && !slots.length" class="m-0 text-xs text-slate-500">
            {{ t('TRY.EMPTY') }}
          </p>
          <ul v-if="slots && slots.length" class="m-0 text-sm">
            <li v-for="slot in slots" :key="`${slot.starts_at}${slot.user_id}`">
              {{ slotText(slot) }}
            </li>
          </ul>
        </section>
      </div>

      <footer
        v-if="canEdit"
        class="flex justify-end gap-2 p-4 border-t border-slate-100 dark:border-slate-700"
      >
        <woot-button variant="clear" @click="$emit('close')">
          {{ t('CANCEL') }}
        </woot-button>
        <woot-button :is-loading="saving" @click="save">
          {{ t('SAVE') }}
        </woot-button>
      </footer>
    </div>
  </div>
</template>
