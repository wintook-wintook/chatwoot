<!--
  CrmZeus Q3.1 — parámetros de las cotizaciones de la cuenta (preferencias de la
  empresa en CRMZeus), dentro de Catálogos. Cada casilla se guarda al cambiarla.
  Solo el Administrador las cambia; los demás las ven deshabilitadas.
  S0: arriba, la «Conexión ERP» de la que CrmZeus sincroniza (Contpaq, MyBusiness POS,
  Microsip o SAE). S0.1 (2026-12-18): ya no se elige aquí; se configura en Ajustes ›
  Integraciones › Sistema administrativo (ERP) y aquí solo se muestra.
-->
<script>
import { useAlert } from 'dashboard/composables';
import { frontendURL } from 'dashboard/helper/URLHelper';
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
    return { settings: null, saving: false, keys: KEYS };
  },
  computed: {
    erpConnection() {
      return this.settings ? this.settings.erp_connection : null;
    },
    integrationURL() {
      return frontendURL(
        `accounts/${this.$route.params.accountId}/settings/integrations/erp`
      );
    },
  },
  mounted() {
    this.fetch();
  },
  methods: {
    erpLabel(connection) {
      return this.$t(
        `CRM_ZEUS.QUOTE_SETTINGS.ERP_TYPES.${connection.erp_type.toUpperCase()}`
      );
    },
    async fetch() {
      try {
        const { data } = await CrmCatalogs.settings();
        this.settings = data.settings;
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
      <p class="max-w-xl m-0 mb-6 text-sm text-slate-700 dark:text-slate-200">
        <template v-if="erpConnection">
          {{ $t('CRM_ZEUS.QUOTE_SETTINGS.ERP_CONNECTION') }}:
          <strong>{{ erpConnection.name }}</strong>
          · {{ erpLabel(erpConnection) }}
        </template>
        <template v-else>{{ $t('CRM_ZEUS.QUOTE_SETTINGS.ERP_NONE') }}</template>
        <router-link
          :to="integrationURL"
          class="block text-xs text-woot-600 dark:text-woot-400"
        >
          {{ $t('CRM_ZEUS.QUOTE_SETTINGS.ERP_CONFIGURE') }}
        </router-link>
      </p>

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
  </div>
</template>
