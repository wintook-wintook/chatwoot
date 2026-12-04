<!--
  Ajustes › Portales › Portal del cliente — qué ve y qué puede hacer cada cliente en su portal (/cliente): sus
  cotizaciones, sus equipos (para anotar km u horas), abrir solicitudes nuevas y la liga al Centro de ayuda. La liga
  de cada cliente se comparte desde su organización, su contacto o el caso.
-->
<script>
import { useAlert } from 'dashboard/composables';
import CaseSettingsAPI from 'dashboard/api/caseSettings';
import PortalsAPI from 'dashboard/api/helpCenter/portals';

const TOGGLES = ['quotes', 'equipment', 'requests'];

export default {
  name: 'ClientPortalSettings',
  data() {
    return {
      TOGGLES,
      form: {
        quotes: true,
        equipment: true,
        requests: true,
        help_center_id: '',
      },
      helpCenters: [],
      loading: true,
      saving: false,
    };
  },
  async mounted() {
    try {
      const [{ data }, centers] = await Promise.all([
        CaseSettingsAPI.show(),
        PortalsAPI.get().catch(() => ({ data: { payload: [] } })),
      ]);
      const saved = data.client_portal || {};
      this.form = {
        ...this.form,
        ...saved,
        help_center_id: saved.help_center_id || '',
      };
      this.helpCenters = centers.data.payload || [];
    } finally {
      this.loading = false;
    }
  },
  methods: {
    t(key) {
      return this.$t(`CASE_TICKETS.PORTALS.CLIENT.${key}`);
    },
    async save() {
      this.saving = true;
      try {
        await CaseSettingsAPI.updateSettings({
          case_setting: {
            client_portal: {
              ...this.form,
              help_center_id: this.form.help_center_id || null,
            },
          },
        });
        useAlert(this.t('SAVED'));
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('ERROR'));
      } finally {
        this.saving = false;
      }
    },
  },
};
</script>

<template>
  <div class="flex flex-col max-w-3xl gap-4 p-6">
    <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
      {{ t('HELP') }}
    </p>
    <woot-loading-state v-if="loading" />
    <form
      v-else
      class="flex flex-col gap-3 p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      @submit.prevent="save"
    >
      <p class="m-0 text-sm font-semibold">{{ t('ALWAYS') }}</p>
      <ul class="pl-5 m-0 text-sm list-disc">
        <li v-for="key in ['CASES', 'CLIENT_TASKS', 'OUR_TASKS']" :key="key">
          <span class="font-medium">{{ t(`${key}`) }}</span>
          <span class="text-slate-500"> {{ t(`${key}_HINT`) }}</span>
        </li>
      </ul>
      <p class="m-0 mt-2 text-sm font-semibold">{{ t('OPTIONAL') }}</p>
      <label
        v-for="key in TOGGLES"
        :key="key"
        class="flex items-start gap-2 text-sm"
      >
        <input v-model="form[key]" type="checkbox" class="!m-0 mt-1" />
        <span>
          <span class="font-medium">{{ t(`${key.toUpperCase()}`) }}</span>
          <span class="block text-xs text-slate-500">
            {{ t(`${key.toUpperCase()}_HINT`) }}
          </span>
        </span>
      </label>
      <label class="text-sm">
        {{ t('HELP_CENTER') }}
        <select v-model="form.help_center_id" class="!mb-0">
          <option value="">{{ t('NO_HELP_CENTER') }}</option>
          <option v-for="hc in helpCenters" :key="hc.id" :value="hc.id">
            {{ hc.name }}
          </option>
        </select>
      </label>
      <p class="m-0 text-xs text-slate-500">{{ t('WHERE') }}</p>
      <div class="flex justify-end">
        <woot-submit-button :button-text="t('SAVE')" :loading="saving" />
      </div>
    </form>
  </div>
</template>
