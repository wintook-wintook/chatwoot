<!--
  CrmZeus S1 — sincronización desde el ERP, como la pantalla syncUM de master2:
  pestañas Catálogos · Vendedores · Artículos · Clientes (S3).
  Vendedores no importa: liga los del ERP con usuarios (SellerLinks). «Sincronizar»
  trae los datos del ERP y manda un renglón a la vez, con bitácora («Sincronizado» o
  el error) y avance n / total. Antes revisa que el ERP sea la misma empresa; si no,
  ofrece «Desligar todo». Solo el Administrador.
-->
<script>
import { useAlert } from 'dashboard/composables';
import CrmCatalogs from 'dashboard/api/crmCatalogs';
import SellerLinks from './SellerLinks.vue';
import SyncFilters from './SyncFilters.vue';
import { errorMessage, newSyncFilters, syncFilterParams } from './crmHelpers';

const TABS = [
  { id: 'catalogs', ready: true },
  { id: 'sellers', ready: true },
  { id: 'articles', ready: true },
  { id: 'customers', ready: true },
];

export default {
  name: 'CrmSyncPanel',
  components: { SellerLinks, SyncFilters },
  props: {
    isAdmin: { type: Boolean, default: false },
  },
  data() {
    return {
      tabs: TABS,
      tab: 'catalogs',
      filters: { articles: newSyncFilters(), customers: newSyncFilters() },
      running: false,
      action: '',
      done: 0,
      total: 0,
      log: [],
      company: null,
      mismatch: '',
      unlinks: 0, // «Desligar todo» vuelve a leer la pestaña Vendedores
      counts: { ok: 0, errors: 0 },
    };
  },
  computed: {
    progress() {
      return this.total ? `${this.done} / ${this.total}` : '';
    },
  },
  methods: {
    selectTab(id) {
      if (this.tab === id) return;
      this.tab = id;
      this.action = '';
      this.log = [];
    },
    sectionTitle(key) {
      return this.$t(`CRM_ZEUS.SYNC.SECTIONS.${key.toUpperCase()}`);
    },
    addLog(entry) {
      this.log.push({ id: this.log.length, ...entry });
      this.$nextTick(() => {
        const box = this.$refs.log;
        if (box) box.scrollTop = box.scrollHeight;
      });
    },
    async run() {
      const tabFilters = this.filters[this.tab];
      const { params, error: invalid } = tabFilters
        ? syncFilterParams(tabFilters)
        : {};
      if (invalid) {
        this.action = this.$t(`CRM_ZEUS.SYNC.FILTERS.${invalid}`);
        return;
      }
      this.running = true;
      this.log = [];
      this.mismatch = '';
      this.counts = { ok: 0, errors: 0 };
      this.action = this.$t('CRM_ZEUS.SYNC.FETCHING');
      try {
        const { data } = await CrmCatalogs.syncData(this.tab, params);
        this.company = data.company;
        // eslint-disable-next-line no-restricted-syntax
        for (const section of data.sections) {
          // eslint-disable-next-line no-await-in-loop
          await this.syncSection(section);
        }
        this.action = this.$t('CRM_ZEUS.SYNC.FINISHED', this.counts);
      } catch (error) {
        const body = (error.response && error.response.data) || {};
        if (body.company_mismatch) this.mismatch = body.message;
        this.action = errorMessage(error, this.$t('CRM_ZEUS.ERROR'));
      } finally {
        this.running = false;
        this.total = 0;
      }
    },
    async syncSection(section) {
      const title = this.sectionTitle(section.key);
      this.action = this.$t('CRM_ZEUS.SYNC.SYNCING', { section: title });
      this.addLog({ type: 'section', text: title });
      this.total = section.rows.length;
      this.done = 0;
      if (!section.rows.length) {
        this.addLog({ type: 'empty', text: this.$t('CRM_ZEUS.SYNC.NO_DATA') });
        return;
      }
      // eslint-disable-next-line no-restricted-syntax
      for (const row of section.rows) {
        const label = [row.characteristic, row.name]
          .filter(Boolean)
          .join(' · ');
        let result;
        try {
          // eslint-disable-next-line no-await-in-loop
          const { data } = await CrmCatalogs.syncRow(
            this.tab,
            section.key,
            row
          );
          result = data;
        } catch (error) {
          result = {
            ok: false,
            error: errorMessage(error, this.$t('CRM_ZEUS.ERROR')),
          };
        }
        if (result.ok) this.counts.ok += 1;
        else this.counts.errors += 1;
        this.addLog({
          type: result.ok ? 'ok' : 'error',
          text: `${row.erp_id} - ${label}`,
          result: result.ok ? this.syncedText(result) : result.error,
        });
        this.done += 1;
      }
    },
    // «Sincronizado», con los avisos del servidor si los hay.
    syncedText({ notes = [] }) {
      const synced = this.$t('CRM_ZEUS.SYNC.SYNCED');
      return notes.length ? `${synced} (${notes.join('; ')})` : synced;
    },
    async unlink() {
      if (!(await this.$refs.unlinkDialog.showConfirmation())) return;
      try {
        await CrmCatalogs.syncUnlink();
        this.mismatch = '';
        this.company = null;
        this.unlinks += 1;
        this.action = this.$t('CRM_ZEUS.SYNC.UNLINKED');
        useAlert(this.$t('CRM_ZEUS.SYNC.UNLINKED'));
      } catch (error) {
        useAlert(errorMessage(error, this.$t('CRM_ZEUS.ERROR')));
      }
    },
  },
};
</script>

<template>
  <div class="flex flex-col h-full max-w-3xl gap-3">
    <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
      {{ $t('CRM_ZEUS.SYNC.DESCRIPTION') }}
    </p>
    <p v-if="!isAdmin" class="m-0 text-sm text-slate-500">
      {{ $t('CRM_ZEUS.SYNC.ADMIN_ONLY') }}
    </p>
    <template v-else>
      <div class="flex gap-1 border-b border-slate-100 dark:border-slate-700">
        <button
          v-for="item in tabs"
          :key="item.id"
          type="button"
          class="px-3 py-2 -mb-px text-sm border-b-2"
          :class="
            tab === item.id
              ? 'border-woot-500 text-woot-700 font-medium'
              : 'border-transparent text-slate-500'
          "
          :disabled="running || !item.ready"
          :title="item.ready ? '' : $t('CRM_ZEUS.SYNC.SOON')"
          @click="selectTab(item.id)"
        >
          {{ $t(`CRM_ZEUS.SYNC.TABS.${item.id.toUpperCase()}`) }}
          <span v-if="!item.ready" class="text-xs">
            ({{ $t('CRM_ZEUS.SYNC.SOON') }})
          </span>
        </button>
      </div>

      <SyncFilters
        v-if="filters[tab]"
        :key="`${tab}-${unlinks}`"
        v-model="filters[tab]"
        :disabled="running"
        :with-classification="tab === 'articles'"
        @mismatch="mismatch = $event"
      />
      <div v-if="tab !== 'sellers'" class="flex items-center gap-3">
        <woot-button
          size="small"
          icon="arrow-clockwise"
          :is-loading="running"
          :disabled="running"
          @click="run"
        >
          {{ $t('CRM_ZEUS.SYNC.RUN') }}
        </woot-button>
        <span
          class="text-sm italic font-medium text-slate-700 dark:text-slate-200"
        >
          {{ action || $t('CRM_ZEUS.SYNC.READY') }}
        </span>
        <span class="ml-auto text-sm text-slate-500">{{ progress }}</span>
      </div>
      <p v-if="company" class="m-0 text-xs text-slate-500">
        {{ $t('CRM_ZEUS.SYNC.COMPANY', company) }}
      </p>

      <div
        v-if="mismatch"
        class="flex items-start gap-3 p-3 text-sm text-red-800 rounded-md bg-red-50"
      >
        <span class="flex-1">{{ mismatch }}</span>
        <woot-button
          size="small"
          color-scheme="alert"
          variant="smooth"
          @click="unlink"
        >
          {{ $t('CRM_ZEUS.SYNC.UNLINK') }}
        </woot-button>
      </div>

      <SellerLinks
        v-if="tab === 'sellers'"
        :key="unlinks"
        @company="company = $event"
        @mismatch="mismatch = $event"
      />
      <div
        v-else
        ref="log"
        class="flex-1 min-h-[12rem] max-h-[28rem] overflow-auto p-3 text-sm rounded-md bg-slate-25 dark:bg-slate-800 border border-slate-100 dark:border-slate-700"
      >
        <div v-for="entry in log" :key="entry.id">
          <p
            v-if="entry.type === 'section'"
            class="mt-2 mb-1 font-semibold text-slate-800 dark:text-slate-100"
          >
            {{ `${entry.text}…` }}
          </p>
          <p v-else-if="entry.type === 'empty'" class="m-0 pl-4 text-red-600">
            {{ entry.text }}
          </p>
          <p v-else class="m-0 pl-4 text-slate-700 dark:text-slate-200">
            {{ `${entry.text}…` }}
            <span
              :class="entry.type === 'ok' ? 'text-green-700' : 'text-red-600'"
            >
              {{ entry.result }}
            </span>
          </p>
        </div>
      </div>
    </template>

    <woot-confirm-modal
      ref="unlinkDialog"
      :title="$t('CRM_ZEUS.SYNC.UNLINK')"
      :description="$t('CRM_ZEUS.SYNC.UNLINK_CONFIRM')"
      :confirm-label="$t('CRM_ZEUS.SYNC.UNLINK')"
      :cancel-label="$t('CRM_ZEUS.CANCEL')"
    />
  </div>
</template>
