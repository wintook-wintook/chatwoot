<!--
  CrmZeus S0.1 — Ajustes › Integraciones › «Sistema administrativo (ERP)» (solo Administrador).
  Una sola conexión por cuenta: la que usa la sincronización. Ya conectada muestra a dónde apunta
  (ERP, motor, servidor, base, usuario y la empresa), con Probar, Editar y Desconectar.
  Motores: Microsip solo Firebird; SAE Firebird o SQL Server; CONTPAQi y MyBusiness POS solo SQL Server.
-->
<script>
import { useAlert } from 'dashboard/composables';
import IntegrationsAPI from 'dashboard/api/integrations';
import BaseSettingsHeader from '../../components/BaseSettingsHeader.vue';
import SettingsLayout from '../../SettingsLayout.vue';

const ERP_TYPES = ['contpaq', 'microsip', 'sae', 'mybusiness'];
const ERP_ENGINES = {
  contpaq: ['mssql'],
  microsip: ['firebird'],
  sae: ['firebird', 'mssql'],
  mybusiness: ['mssql'],
};
const DEFAULT_PORTS = { firebird: 3050, mssql: 1433 };

const emptyForm = () => ({
  erp_type: 'contpaq',
  engine: 'mssql',
  host: '',
  port: DEFAULT_PORTS.mssql,
  database: '',
  company_suffix: '',
  username: '',
  password: '',
  tds_version: '7.0',
});

export default {
  components: { BaseSettingsHeader, SettingsLayout },
  data() {
    return {
      loading: true,
      saving: false,
      testing: false,
      editing: false,
      connection: null,
      company: null,
      linkedCount: 0,
      testResult: null,
      form: emptyForm(),
      erpTypes: ERP_TYPES,
    };
  },
  computed: {
    showForm() {
      return this.editing || !this.connection;
    },
    allowedEngines() {
      return ERP_ENGINES[this.form.erp_type] || ['mssql'];
    },
    isSae() {
      return this.form.erp_type === 'sae';
    },
    canSave() {
      const { host, port, database } = this.form;
      const password = this.connection || this.form.password;
      return !!(host && port && database && password) && !this.saving;
    },
    // La empresa de la última prueba o, si no se ha probado, la que guardó la sincronización.
    shownCompany() {
      return (this.testResult && this.testResult.company) || this.company;
    },
    details() {
      const c = this.connection;
      const rows = [
        [this.$t('ERP.INTEGRATION.ERP_TYPE'), this.erpLabel(c.erp_type)],
        [this.$t('ERP.INTEGRATION.ENGINE'), this.engineLabel(c.engine)],
        [this.$t('ERP.INTEGRATION.SERVER'), `${c.host}:${c.port}`],
        [this.$t('ERP.INTEGRATION.DATABASE'), c.database],
        [this.$t('ERP.INTEGRATION.USERNAME'), c.username || '—'],
      ];
      if (c.company_suffix) {
        rows.push([
          this.$t('ERP.INTEGRATION.COMPANY_SUFFIX'),
          c.company_suffix,
        ]);
      }
      if (this.shownCompany) {
        const { name, rfc } = this.shownCompany;
        rows.push([
          this.$t('ERP.INTEGRATION.COMPANY'),
          [name, rfc && `RFC ${rfc}`].filter(Boolean).join(' · '),
        ]);
      }
      return rows.map(([label, value]) => ({ label, value }));
    },
  },
  watch: {
    // Al cambiar de ERP: el motor que le toca y su puerto de siempre.
    'form.erp_type'() {
      if (!this.allowedEngines.includes(this.form.engine)) {
        this.form.engine = this.allowedEngines[0];
      }
    },
    'form.engine'(engine, previous) {
      if (!this.form.port || this.form.port === DEFAULT_PORTS[previous]) {
        this.form.port = DEFAULT_PORTS[engine];
      }
    },
  },
  mounted() {
    this.fetch();
  },
  methods: {
    erpLabel(type) {
      return this.$t(`ERP.TYPES.${(type || 'generic').toUpperCase()}`);
    },
    engineLabel(engine) {
      return this.$t(`ERP.INTEGRATION.ENGINES.${(engine || '').toUpperCase()}`);
    },
    apply(data) {
      this.connection = data.connection;
      this.company = data.company;
      this.linkedCount = data.linked_count || 0;
    },
    async fetch() {
      this.loading = true;
      try {
        const { data } = await IntegrationsAPI.erp();
        this.apply(data);
      } catch (error) {
        useAlert(this.$t('ERP.INTEGRATION.LOAD_ERROR'));
      } finally {
        this.loading = false;
      }
    },
    startEdit() {
      const c = this.connection;
      this.form = {
        ...emptyForm(),
        erp_type: c.erp_type,
        engine: c.engine,
        host: c.host,
        port: c.port,
        database: c.database,
        company_suffix: c.company_suffix || '',
        username: c.username || '',
        tds_version: c.tds_version || '7.0',
      };
      this.editing = true;
    },
    cancelEdit() {
      this.editing = false;
      this.form = emptyForm();
    },
    async save() {
      this.saving = true;
      try {
        const payload = { ...this.form };
        if (!this.isSae) payload.company_suffix = '';
        const { data } = await IntegrationsAPI.updateErp(payload);
        this.apply(data);
        this.editing = false;
        this.form = emptyForm();
        useAlert(this.$t('ERP.INTEGRATION.SAVED'));
        this.test();
      } catch (error) {
        const message = error.response && error.response.data;
        useAlert(
          (message && message.error) || this.$t('ERP.INTEGRATION.SAVE_ERROR')
        );
      } finally {
        this.saving = false;
      }
    },
    async test() {
      this.testing = true;
      this.testResult = null;
      try {
        const { data } = await IntegrationsAPI.testErp();
        this.testResult = data;
      } catch (error) {
        this.testResult = { ok: false, error: error.message };
      } finally {
        this.testing = false;
      }
    },
    async disconnect() {
      const ok = await this.$refs.disconnectDialog.showConfirmation();
      if (!ok) return;
      try {
        const { data } = await IntegrationsAPI.disconnectErp();
        this.apply(data);
        this.testResult = null;
        this.form = emptyForm();
        useAlert(this.$t('ERP.INTEGRATION.DISCONNECTED'));
      } catch (error) {
        useAlert(this.$t('ERP.INTEGRATION.SAVE_ERROR'));
      }
    },
  },
};
</script>

<template>
  <SettingsLayout
    :is-loading="loading"
    :loading-message="$t('ERP.INTEGRATION.LOADING')"
  >
    <template #header>
      <BaseSettingsHeader
        :title="$t('ERP.INTEGRATION.TITLE')"
        :description="$t('ERP.INTEGRATION.DESCRIPTION')"
        feature-name="integrations"
        :back-button-label="$t('INTEGRATION_SETTINGS.HEADER')"
      />
    </template>
    <template #body>
      <div class="flex flex-col max-w-2xl gap-4">
        <!-- Conectada: a dónde apunta -->
        <div
          v-if="connection && !editing"
          class="p-4 bg-white border rounded-xl border-slate-100 dark:bg-slate-800 dark:border-slate-700"
        >
          <div class="flex items-center gap-3 mb-4">
            <img
              src="/dashboard/images/integrations/erp.png"
              class="w-10 h-10 rounded-md"
            />
            <div>
              <p
                class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
              >
                {{ $t('ERP.INTEGRATION.CONNECTED') }}
              </p>
              <p class="m-0 text-sm text-slate-500">{{ connection.name }}</p>
            </div>
          </div>
          <dl class="grid grid-cols-[auto_1fr] gap-x-6 gap-y-2 m-0 text-sm">
            <template v-for="row in details">
              <dt :key="`label-${row.label}`" class="text-slate-500">
                {{ row.label }}
              </dt>
              <dd
                :key="`value-${row.label}`"
                class="m-0 font-medium break-all text-slate-800 dark:text-slate-100"
              >
                {{ row.value }}
              </dd>
            </template>
          </dl>
          <p
            v-if="testResult"
            class="mt-4 mb-0 text-sm"
            :class="testResult.ok ? 'text-green-700' : 'text-red-600'"
          >
            {{
              testResult.ok
                ? $t('ERP.INTEGRATION.TEST_OK')
                : $t('ERP.INTEGRATION.TEST_FAILED', { error: testResult.error })
            }}
          </p>
          <p v-if="linkedCount" class="mt-2 mb-0 text-xs text-slate-500">
            {{ $t('ERP.INTEGRATION.LINKED', { count: linkedCount }) }}
          </p>
          <div
            class="flex flex-wrap gap-2 pt-3 mt-4 border-t border-slate-100 dark:border-slate-700"
          >
            <woot-button
              size="small"
              variant="smooth"
              color-scheme="success"
              icon="checkmark"
              :is-loading="testing"
              @click="test"
            >
              {{ $t('ERP.INTEGRATION.TEST') }}
            </woot-button>
            <woot-button
              size="small"
              variant="smooth"
              color-scheme="secondary"
              icon="edit"
              @click="startEdit"
            >
              {{ $t('ERP.INTEGRATION.EDIT') }}
            </woot-button>
            <woot-button
              size="small"
              variant="smooth"
              color-scheme="alert"
              icon="delete"
              @click="disconnect"
            >
              {{ $t('ERP.INTEGRATION.DISCONNECT') }}
            </woot-button>
          </div>
        </div>

        <!-- Conectar o editar -->
        <form
          v-if="showForm"
          class="flex flex-col gap-3 p-4 bg-white border rounded-xl border-slate-100 dark:bg-slate-800 dark:border-slate-700"
          @submit.prevent="save"
        >
          <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
            {{ $t('ERP.INTEGRATION.FORM_HINT') }}
          </p>
          <p
            v-if="editing && linkedCount"
            class="m-0 text-xs text-amber-700 dark:text-amber-400"
          >
            {{ $t('ERP.INTEGRATION.EDIT_WARNING', { count: linkedCount }) }}
          </p>
          <div class="grid grid-cols-1 gap-x-4 sm:grid-cols-2">
            <label>
              {{ $t('ERP.INTEGRATION.ERP_TYPE') }}
              <select v-model="form.erp_type">
                <option v-for="type in erpTypes" :key="type" :value="type">
                  {{ erpLabel(type) }}
                </option>
              </select>
            </label>
            <label>
              {{ $t('ERP.INTEGRATION.ENGINE') }}
              <select
                v-model="form.engine"
                :disabled="allowedEngines.length === 1"
              >
                <option
                  v-for="engine in allowedEngines"
                  :key="engine"
                  :value="engine"
                >
                  {{ engineLabel(engine) }}
                </option>
              </select>
            </label>
            <label>
              {{ $t('ERP.INTEGRATION.HOST') }}
              <input v-model.trim="form.host" type="text" />
            </label>
            <label>
              {{ $t('ERP.INTEGRATION.PORT') }}
              <input v-model.number="form.port" type="number" min="1" />
            </label>
            <label class="sm:col-span-2">
              {{ $t('ERP.INTEGRATION.DATABASE') }}
              <input v-model.trim="form.database" type="text" />
              <span class="block text-xs text-slate-500">
                {{ $t('ERP.CONNECTIONS.FORM.DATABASE_HINT') }}
              </span>
            </label>
            <label v-if="isSae">
              {{ $t('ERP.INTEGRATION.COMPANY_SUFFIX') }}
              <input v-model.trim="form.company_suffix" type="text" />
            </label>
            <label v-if="form.engine === 'mssql'">
              {{ $t('ERP.CONNECTIONS.FORM.TDS_VERSION') }}
              <input v-model.trim="form.tds_version" type="text" />
            </label>
            <label>
              {{ $t('ERP.INTEGRATION.USERNAME') }}
              <input
                v-model.trim="form.username"
                type="text"
                autocomplete="off"
              />
            </label>
            <label>
              {{ $t('ERP.INTEGRATION.PASSWORD') }}
              <input
                v-model="form.password"
                type="password"
                autocomplete="new-password"
              />
              <span v-if="connection" class="block text-xs text-slate-500">
                {{ $t('ERP.CONNECTIONS.FORM.PASSWORD_KEEP') }}
              </span>
            </label>
          </div>
          <div class="flex gap-2">
            <woot-button :disabled="!canSave" :is-loading="saving">
              {{ $t('ERP.INTEGRATION.SAVE') }}
            </woot-button>
            <woot-button
              v-if="editing"
              type="button"
              variant="clear"
              @click="cancelEdit"
            >
              {{ $t('ERP.INTEGRATION.CANCEL') }}
            </woot-button>
          </div>
        </form>
      </div>
      <woot-confirm-modal
        ref="disconnectDialog"
        :title="$t('ERP.INTEGRATION.DISCONNECT_TITLE')"
        :description="
          $t(
            linkedCount
              ? 'ERP.INTEGRATION.DISCONNECT_LINKED'
              : 'ERP.INTEGRATION.DISCONNECT_CONFIRM',
            { count: linkedCount }
          )
        "
        :confirm-label="$t('ERP.INTEGRATION.DISCONNECT')"
        :cancel-label="$t('ERP.INTEGRATION.CANCEL')"
      />
    </template>
  </SettingsLayout>
</template>
