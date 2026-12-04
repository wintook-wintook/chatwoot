<!--
  CrmZeus Q3.1 — parámetros de las cotizaciones de la cuenta (preferencias de la
  empresa en CRMZeus), dentro de Catálogos. Cada casilla se guarda al cambiarla.
  Solo el Administrador las cambia; los demás las ven deshabilitadas.
  S0: arriba, la «Conexión ERP» de la que CrmZeus sincroniza (Contpaq, MyBusiness POS,
  Microsip o SAE); el tipo de ERP sale de la conexión.
-->
<script>
import { useAlert } from 'dashboard/composables';
import CrmCatalogs from 'dashboard/api/crmCatalogs';
import Spinner from 'shared/components/Spinner.vue';
import { errorMessage } from './crmHelpers';

// Parámetros de master2: VALIDAR_FECHA_ENTREGA y MOSTRAR_NOTAS; Q4 — componentes de kit
// en la página que ve el cliente (/cotizacion-crm/:token).
const KEYS = [
  'require_delivery_date',
  'show_article_notes',
  'show_kit_components',
];

export default {
  name: 'CrmQuoteSettingsPanel',
  components: { Spinner },
  props: {
    isAdmin: { type: Boolean, default: false },
  },
  data() {
    return { settings: null, connections: [], saving: false, keys: KEYS };
  },
  mounted() {
    this.fetch();
  },
  methods: {
    // S1 — con registros ya ligados, cambiar la conexión se confirma: si es otra empresa,
    // la sincronización se detiene hasta «Desligar todo».
    async changeConnection(event) {
      const value = event.target.value || null;
      if (this.settings.erp_linked_count) {
        const ok = await this.$refs.connectionDialog.showConfirmation();
        if (!ok) {
          event.target.value = this.settings.external_db_connection_id || '';
          return;
        }
      }
      this.toggle('external_db_connection_id', value);
    },
    erpLabel(connection) {
      return this.$t(
        `CRM_ZEUS.QUOTE_SETTINGS.ERP_TYPES.${connection.erp_type.toUpperCase()}`
      );
    },
    async fetch() {
      try {
        const { data } = await CrmCatalogs.settings();
        this.settings = data.settings;
        this.connections = data.erp_connections;
      } catch (error) {
        useAlert(errorMessage(error, this.$t('CRM_ZEUS.ERROR')));
      }
    },
    async toggle(key, value) {
      const previous = this.settings[key];
      this.settings[key] = value;
      this.saving = true;
      try {
        const { data } = await CrmCatalogs.updateSettings({ [key]: value });
        this.settings = data.settings;
        this.connections = data.erp_connections;
        useAlert(this.$t('CRM_ZEUS.CATALOGS.SAVED'));
      } catch (error) {
        this.settings[key] = previous;
        useAlert(errorMessage(error, this.$t('CRM_ZEUS.ERROR')));
      } finally {
        this.saving = false;
      }
    },
  },
};
</script>

<template>
  <div>
    <Spinner v-if="!settings" />
    <template v-else>
      <h3
        class="m-0 mb-1 text-sm font-semibold text-slate-800 dark:text-slate-100"
      >
        {{ $t('CRM_ZEUS.QUOTE_SETTINGS.ERP_TITLE') }}
      </h3>
      <label class="block max-w-xl mb-6 text-sm">
        {{ $t('CRM_ZEUS.QUOTE_SETTINGS.ERP_CONNECTION') }}
        <select
          :value="settings.external_db_connection_id || ''"
          :disabled="!isAdmin || saving"
          @change="changeConnection($event)"
        >
          <option value="">{{ $t('CRM_ZEUS.QUOTE_SETTINGS.ERP_NONE') }}</option>
          <option
            v-for="connection in connections"
            :key="connection.id"
            :value="connection.id"
          >
            {{ connection.name }} · {{ erpLabel(connection) }}
            {{
              connection.active
                ? ''
                : $t('CRM_ZEUS.QUOTE_SETTINGS.ERP_INACTIVE')
            }}
          </option>
        </select>
        <span class="block text-xs text-slate-500">
          {{
            $t(
              connections.length
                ? 'CRM_ZEUS.QUOTE_SETTINGS.ERP_CONNECTION_HINT'
                : 'CRM_ZEUS.QUOTE_SETTINGS.ERP_NO_CONNECTIONS'
            )
          }}
        </span>
      </label>

      <h3
        class="m-0 mb-1 text-sm font-semibold text-slate-800 dark:text-slate-100"
      >
        {{ $t('CRM_ZEUS.QUOTE_SETTINGS.QUOTES_TITLE') }}
      </h3>
      <p class="max-w-xl m-0 mb-4 text-sm text-slate-600 dark:text-slate-300">
        {{ $t('CRM_ZEUS.QUOTE_SETTINGS.DESCRIPTION') }}
      </p>
    </template>
    <div v-if="settings" class="flex flex-col gap-4">
      <label
        v-for="key in keys"
        :key="key"
        class="flex items-start max-w-xl gap-2 text-sm"
      >
        <input
          :checked="settings[key]"
          type="checkbox"
          class="!m-0 mt-0.5"
          :disabled="!isAdmin || saving"
          @change="toggle(key, $event.target.checked)"
        />
        <span>
          {{ $t(`CRM_ZEUS.QUOTE_SETTINGS.${key.toUpperCase()}`) }}
          <span class="block text-xs text-slate-500">
            {{ $t(`CRM_ZEUS.QUOTE_SETTINGS.${key.toUpperCase()}_HINT`) }}
          </span>
        </span>
      </label>
    </div>
    <woot-confirm-modal
      ref="connectionDialog"
      :title="$t('CRM_ZEUS.QUOTE_SETTINGS.ERP_CHANGE_TITLE')"
      :description="
        $t('CRM_ZEUS.QUOTE_SETTINGS.ERP_CHANGE_CONFIRM', {
          count: settings ? settings.erp_linked_count : 0,
        })
      "
      :confirm-label="$t('CRM_ZEUS.QUOTE_SETTINGS.ERP_CHANGE_OK')"
      :cancel-label="$t('CRM_ZEUS.CANCEL')"
    />
  </div>
</template>
