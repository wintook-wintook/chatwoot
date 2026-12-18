<!--
  Almacenamiento y archivos (2026-12-11) — Ajustes › Tu empresa › Datos (Administrador):
  - cuánto guarda la empresa en Kontrolya y su límite (conversaciones y evidencias de campo; lo de Drive no cuenta);
  - Google Drive de la empresa: ahí va lo que se sube a mano al expediente y lo que el cliente sube en su portal;
  - «Borrar adjuntos viejos de las conversaciones» (apagado por omisión);
  - los tamaños máximos por archivo.
-->
<script>
import { useAlert } from 'dashboard/composables';
import DriveConnectionAPI from 'dashboard/api/driveConnection';
import AlternateGoogleNotice from 'dashboard/components/alternates/AlternateGoogleNotice.vue'; // cuentas alternas

export default {
  name: 'AccountStorageSettings',
  components: { AlternateGoogleNotice },
  data() {
    return { storage: null, drive: null, busy: false };
  },
  computed: {
    usedText() {
      return this.human(this.storage.used);
    },
    limitText() {
      return this.human(this.storage.limit);
    },
    barClass() {
      if (this.storage.level === 'full') return 'bg-red-500';
      if (this.storage.level === 'warn') return 'bg-amber-500';
      return 'bg-woot-500';
    },
    barWidth() {
      return `${Math.min(100, Math.max(1, this.storage.percent))}%`;
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    human(bytes) {
      const gb = bytes / 1024 ** 3;
      if (gb >= 1) return `${gb.toFixed(2)} GB`;
      return `${Math.max(0, bytes / 1024 ** 2).toFixed(1)} MB`;
    },
    async load() {
      try {
        const [storage, drive] = await Promise.all([
          DriveConnectionAPI.storage(),
          DriveConnectionAPI.show(),
        ]);
        this.storage = storage.data;
        this.drive = drive.data;
      } catch {
        useAlert(this.$t('GENERAL_SETTINGS.STORAGE.LOAD_ERROR'));
      }
    },
    async connect() {
      this.busy = true;
      try {
        const { data } = await DriveConnectionAPI.connect();
        window.location.href = data.url;
      } catch {
        useAlert(this.$t('GENERAL_SETTINGS.STORAGE.DRIVE_ERROR'));
        this.busy = false;
      }
    },
    async disconnect() {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.$t('GENERAL_SETTINGS.STORAGE.CONFIRM_OFF')))
        return;
      this.busy = true;
      try {
        await DriveConnectionAPI.disconnect();
        await this.load();
      } finally {
        this.busy = false;
      }
    },
    async setRetention(value) {
      try {
        const { data } = await DriveConnectionAPI.updateStorage({
          retention_months: value || null,
        });
        this.storage = data;
        useAlert(this.$t('GENERAL_SETTINGS.STORAGE.SAVED'));
      } catch {
        useAlert(this.$t('GENERAL_SETTINGS.STORAGE.SAVE_ERROR'));
      }
    },
  },
};
</script>

<template>
  <div
    class="flex flex-row p-4 border-b border-slate-25 dark:border-slate-800"
    data-test="storage-settings"
  >
    <div class="flex-grow-0 flex-shrink-0 flex-[25%] min-w-0 py-4 pr-6 pl-0">
      <h4 class="text-lg font-medium text-black-900 dark:text-slate-200">
        {{ $t('GENERAL_SETTINGS.STORAGE.TITLE') }}
      </h4>
      <p>{{ $t('GENERAL_SETTINGS.STORAGE.NOTE') }}</p>
      <AlternateGoogleNotice />
    </div>
    <div
      v-if="storage && drive"
      class="p-4 flex-grow-0 flex-shrink-0 flex-[50%] flex flex-col gap-6"
    >
      <div class="flex flex-col gap-1">
        <span class="text-sm font-medium text-slate-800 dark:text-slate-100">
          {{ $t('GENERAL_SETTINGS.STORAGE.USED') }}
        </span>
        <div class="w-full h-2 overflow-hidden rounded bg-slate-100">
          <div class="h-2" :class="barClass" :style="{ width: barWidth }" />
        </div>
        <span class="text-sm text-slate-600 dark:text-slate-300">
          {{
            $t('GENERAL_SETTINGS.STORAGE.USED_OF', {
              used: usedText,
              limit: limitText,
              percent: storage.percent,
            })
          }}
        </span>
        <span v-if="storage.level === 'full'" class="text-sm text-red-600">
          {{ $t('GENERAL_SETTINGS.STORAGE.FULL') }}
        </span>
        <span class="text-xs text-slate-500">
          {{ $t('GENERAL_SETTINGS.STORAGE.WHAT_COUNTS') }}
        </span>
      </div>

      <div class="flex flex-col gap-2">
        <span class="text-sm font-medium text-slate-800 dark:text-slate-100">
          {{ $t('GENERAL_SETTINGS.STORAGE.DRIVE') }}
        </span>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{ $t('GENERAL_SETTINGS.STORAGE.DRIVE_NOTE') }}
        </p>
        <div v-if="drive.connected" class="flex flex-wrap items-center gap-2">
          <span class="text-sm" data-test="drive-connected">
            {{
              $t('GENERAL_SETTINGS.STORAGE.DRIVE_ON', {
                email: drive.google_email,
              })
            }}
          </span>
          <woot-button
            size="small"
            variant="smooth"
            color-scheme="alert"
            :is-loading="busy"
            @click="disconnect"
          >
            {{ $t('GENERAL_SETTINGS.STORAGE.DRIVE_DISCONNECT') }}
          </woot-button>
        </div>
        <div v-else class="flex flex-col items-start gap-1">
          <woot-button
            size="small"
            icon="cloud"
            :is-loading="busy"
            data-test="drive-connect"
            @click="connect"
          >
            {{ $t('GENERAL_SETTINGS.STORAGE.DRIVE_CONNECT') }}
          </woot-button>
          <span class="text-xs text-slate-500">
            {{ $t('GENERAL_SETTINGS.STORAGE.DRIVE_TIP') }}
          </span>
        </div>
      </div>

      <label class="flex flex-col gap-1">
        <span class="text-sm font-medium text-slate-800 dark:text-slate-100">
          {{ $t('GENERAL_SETTINGS.STORAGE.RETENTION') }}
        </span>
        <select
          :value="storage.retention_months || ''"
          class="!mb-0 !w-64"
          data-test="retention"
          @change="setRetention(Number($event.target.value))"
        >
          <option value="">{{ $t('GENERAL_SETTINGS.STORAGE.NEVER') }}</option>
          <option
            v-for="months in storage.retention_choices"
            :key="months"
            :value="months"
          >
            {{ $t('GENERAL_SETTINGS.STORAGE.AFTER', { months }) }}
          </option>
        </select>
        <span class="text-xs text-slate-500">
          {{ $t('GENERAL_SETTINGS.STORAGE.RETENTION_NOTE') }}
        </span>
      </label>

      <p class="m-0 text-xs text-slate-500">
        {{
          $t('GENERAL_SETTINGS.STORAGE.RULES', {
            chat: storage.rules.chat_mb,
            document: storage.rules.document_mb,
            field: storage.rules.field_mb,
          })
        }}
      </p>
    </div>
  </div>
</template>
