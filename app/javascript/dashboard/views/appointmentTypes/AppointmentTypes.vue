<!--
  Plan-Agenda-Citas — Catálogos › Tipos de cita. Pestañas: Tipos de cita (base) · Horarios del equipo · Cabinas y
  recursos · Reportes (módulo «Agenda avanzada»). «Traer las citas de mis agentes» crea los tipos con lo que tenía cada
  agente y se los asigna.
-->
<script>
import { useAlert } from 'dashboard/composables';
import AppointmentTypesAPI from 'dashboard/api/appointmentTypes';
import AppointmentTypeEditor from './AppointmentTypeEditor.vue';
import TeamSchedules from './TeamSchedules.vue';
import BookingResources from './BookingResources.vue';
import BookingReport from './BookingReport.vue';

const TABS = ['TYPES', 'TEAM', 'RESOURCES', 'REPORT'];

export default {
  name: 'AppointmentTypes',
  components: {
    AppointmentTypeEditor,
    TeamSchedules,
    BookingResources,
    BookingReport,
  },
  data() {
    return { tab: 'TYPES', tabs: TABS, data: null, editing: null };
  },
  computed: {
    types() {
      return (this.data && this.data.appointment_types) || [];
    },
    // Módulo «Agenda avanzada»: lo dice la cuenta (y el servidor lo vuelve a revisar al guardar).
    pro() {
      const accountId = this.$route.params.accountId;
      const has = this.$store.getters['accounts/hasCapability'];
      if (has && accountId) return has(Number(accountId), 'booking_pro');
      return !!(this.data && this.data.pro);
    },
    canEdit() {
      return !!(this.data && this.data.can_edit);
    },
  },
  mounted() {
    this.load();
    this.$store.dispatch('agents/get');
  },
  methods: {
    t(key, params) {
      return this.$t(`APPOINTMENT_TYPES.${key}`, params);
    },
    async load() {
      const { data } = await AppointmentTypesAPI.list();
      this.data = data;
    },
    blank() {
      this.editing = {
        id: null,
        name: '',
        active: true,
        duration_mode: 'fixed',
        minutes: 60,
        modality: 'in_person',
        assignment: 'any',
        customer_chooses: false,
        catalog_item_ids: [],
        resource_ids: [],
        reminder: { on: true, hours_before: 24 },
        rules: {},
        deposit: { on: false },
        hosts: [],
        public: false,
      };
    },
    async importAgents() {
      try {
        const { data } = await AppointmentTypesAPI.importFromAgents();
        useAlert(
          data.created.length
            ? this.t('IMPORTED', { names: data.created.join(', ') })
            : this.t('IMPORTED_NONE')
        );
        this.load();
      } catch (error) {
        useAlert(this.t('ERROR'));
      }
    },
    async remove(type) {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t('DELETE_CONFIRM'))) return;
      await AppointmentTypesAPI.remove(type.id);
      this.load();
    },
    onSaved() {
      this.editing = null;
      this.load();
    },
  },
};
</script>

<template>
  <div class="flex flex-col w-full h-full gap-4 p-6 overflow-y-auto">
    <header class="flex flex-wrap items-start justify-between gap-3">
      <div>
        <h1 class="m-0 text-xl font-bold">{{ t('TITLE') }}</h1>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{ t('SUBTITLE') }}
        </p>
      </div>
      <div v-if="canEdit && tab === 'TYPES'" class="flex gap-2">
        <woot-button variant="smooth" @click="importAgents">
          {{ t('IMPORT') }}
        </woot-button>
        <woot-button icon="add" @click="blank">{{ t('NEW') }}</woot-button>
      </div>
    </header>

    <nav class="flex gap-1 border-b border-slate-100 dark:border-slate-700">
      <button
        v-for="key in tabs"
        :key="key"
        type="button"
        class="px-3 py-2 text-sm border-b-2"
        :class="
          tab === key
            ? 'border-woot-500 text-woot-600 font-medium'
            : 'border-transparent text-slate-500'
        "
        @click="tab = key"
      >
        {{ t(`TABS.${key}`) }}
        <span
          v-if="key !== 'TYPES'"
          class="ml-1 text-[10px] uppercase text-slate-400"
        >
          {{ t('PRO') }}
        </span>
      </button>
    </nav>

    <p v-if="!data" class="text-sm text-slate-500">{{ t('LOADING') }}</p>
    <template v-else-if="tab === 'TYPES'">
      <p v-if="!types.length" class="text-sm text-slate-500">
        {{ t('EMPTY') }}
      </p>
      <div
        v-for="type in types"
        :key="type.id"
        class="flex flex-wrap items-center justify-between gap-3 p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      >
        <div class="flex items-center min-w-0 gap-2">
          <span
            class="w-3 h-3 rounded-full"
            :style="{ background: type.color || '#3b82f6' }"
          />
          <div class="min-w-0">
            <p class="m-0 font-medium">
              {{ type.name }}
              <span v-if="!type.active" class="text-xs text-slate-400">
                {{ t('INACTIVE') }}
              </span>
            </p>
            <p class="m-0 text-xs text-slate-500">
              {{ t('MIN', { n: type.minutes }) }} ·
              {{ t(`MODALITIES.${type.modality}`) }} ·
              {{ t('HOSTS', { n: type.hosts.length }) }}
            </p>
          </div>
        </div>
        <div class="flex gap-2">
          <woot-button size="small" variant="smooth" @click="editing = type">
            {{ t('EDIT') }}
          </woot-button>
          <woot-button
            v-if="canEdit"
            size="small"
            variant="clear"
            color-scheme="alert"
            @click="remove(type)"
          >
            {{ t('DELETE') }}
          </woot-button>
        </div>
      </div>
    </template>
    <p v-else-if="!pro" class="text-sm text-slate-500">{{ t('PRO_HINT') }}</p>
    <TeamSchedules
      v-else-if="tab === 'TEAM'"
      :schedules="data.schedules"
      :can-edit="canEdit"
      @saved="load"
    />
    <BookingResources
      v-else-if="tab === 'RESOURCES'"
      :resources="data.resources"
      :can-edit="canEdit"
      @saved="load"
    />
    <BookingReport v-else />

    <AppointmentTypeEditor
      v-if="editing"
      :type="editing"
      :pro="pro"
      :resources="data.resources"
      :google-user-ids="data.google_user_ids || []"
      :can-edit="canEdit"
      @close="editing = null"
      @saved="onSaved"
    />
  </div>
</template>
