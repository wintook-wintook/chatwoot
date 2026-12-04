<!--
  Plan-Servicio-Taller-Equipos T0/T1 — Catálogos › Tipos de equipo: «Activar taller» (tipo de caso con etapas de taller
  y mano de obra), las plantillas de equipo (Vehículo, Montacargas, Computadora: el usuario agrega las que quiera) y
  los tipos de equipo de la cuenta. Ruta: tickets/equipment-types.
-->
<script>
import { useAlert } from 'dashboard/composables';
import EquipmentTypesAPI from 'dashboard/api/equipmentTypes';
import EquipmentTypeForm from './EquipmentTypeForm.vue';

export default {
  name: 'EquipmentTypes',
  components: { EquipmentTypeForm },
  data() {
    return {
      types: [],
      presets: [],
      workshop: null,
      canEdit: false,
      loading: true,
      editing: null,
      busy: false,
      adding: null,
    };
  },
  computed: {
    // Las plantillas que ya están en la cuenta.
    added() {
      return this.types.map(t => t.preset).filter(Boolean);
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`WORKSHOP.${key}`, params);
    },
    async load() {
      try {
        const { data } = await EquipmentTypesAPI.list();
        this.types = data.equipment_types;
        this.presets = data.presets;
        this.workshop = data.workshop;
        this.canEdit = data.can_edit;
      } finally {
        this.loading = false;
      }
    },
    async setup() {
      this.busy = true;
      try {
        const { data } = await EquipmentTypesAPI.setup();
        useAlert(this.t('SETUP.DONE', { type: data.case_type }));
        await this.load();
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('TYPES.ERROR'));
      } finally {
        this.busy = false;
      }
    },
    async addPreset(preset) {
      this.adding = preset.preset;
      try {
        await EquipmentTypesAPI.addPreset(preset.preset);
        useAlert(this.t('TYPES.SAVED'));
        await this.load();
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('TYPES.ERROR'));
      } finally {
        this.adding = null;
      }
    },
    async remove(type) {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t('TYPES.DELETE_CONFIRM', { name: type.name })))
        return;
      await EquipmentTypesAPI.remove(type.id);
      this.load();
    },
    saved() {
      this.editing = null;
      this.load();
    },
    meterLabel(unit) {
      if (!unit) return this.t('TYPES.FORM.NO_METER');
      return unit === 'km'
        ? this.t('TYPES.FORM.METER_KM')
        : this.t('TYPES.FORM.METER_HOURS');
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 w-full h-full overflow-auto bg-slate-25 dark:bg-slate-900"
  >
    <header
      class="flex flex-wrap items-center justify-between gap-3 px-6 pt-5 pb-3"
    >
      <div>
        <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
          {{ t('TYPES.TITLE') }}
        </h1>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{ t('TYPES.SUBTITLE') }}
        </p>
      </div>
      <woot-button v-if="canEdit" icon="add" @click="editing = {}">
        {{ t('TYPES.NEW') }}
      </woot-button>
    </header>

    <div v-if="!loading" class="flex flex-col gap-4 px-6 pb-8 max-w-4xl">
      <!-- Activar taller -->
      <section
        class="p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      >
        <h2 class="m-0 mb-1 text-base font-semibold">
          {{ t('SETUP.TITLE') }}
        </h2>
        <p v-if="workshop" class="m-0 text-sm text-green-700">
          {{ t('SETUP.ACTIVE', { name: workshop.name }) }}
        </p>
        <p v-else class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{ t('SETUP.INACTIVE') }}
        </p>
        <woot-button
          v-if="canEdit && !workshop"
          class="mt-2"
          size="small"
          :is-loading="busy"
          @click="setup"
        >
          {{ t('SETUP.BUTTON') }}
        </woot-button>
        <router-link
          v-if="workshop"
          class="inline-block mt-2 text-sm text-woot-600"
          :to="{ name: 'workshop_reception' }"
        >
          {{ `${t('SETUP.RECEIVE')} →` }}
        </router-link>
        <!-- El agente de IA del taller vive en Atención a clientes (paso «Taller») -->
        <p v-if="workshop" class="m-0 mt-3 text-xs text-slate-500">
          {{ t('SETUP.AI_AGENT') }}
          <router-link
            class="text-woot-600"
            :to="{
              name: 'ready_agents',
              query: { kind: 'customers', step: 'workshop' },
            }"
          >
            {{ `${t('SETUP.AI_AGENT_LINK')} →` }}
          </router-link>
        </p>
      </section>

      <!-- Plantillas: el usuario agrega las que use -->
      <section
        class="p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      >
        <h2 class="m-0 text-base font-semibold">{{ t('SETUP.PRESETS') }}</h2>
        <p class="m-0 mb-2 text-sm text-slate-600 dark:text-slate-300">
          {{ t('SETUP.PRESETS_HINT') }}
        </p>
        <div
          v-for="preset in presets"
          :key="preset.preset"
          class="flex flex-wrap items-center gap-2 py-2 border-t border-slate-100 dark:border-slate-700"
        >
          <div class="flex-1 min-w-[12rem]">
            <p class="m-0 text-sm font-medium">{{ preset.name }}</p>
            <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
              {{ preset.identifier_label }} ·
              {{ meterLabel(preset.meter_unit) }}
              ·
              {{ preset.intake_items.map(i => i.label).join(', ') }}
            </p>
          </div>
          <span
            v-if="added.includes(preset.preset)"
            class="text-sm text-green-700"
          >
            {{ t('SETUP.ADDED') }}
          </span>
          <woot-button
            v-else-if="canEdit"
            size="small"
            variant="smooth"
            icon="add"
            :is-loading="adding === preset.preset"
            @click="addPreset(preset)"
          >
            {{ t('SETUP.ADD') }}
          </woot-button>
        </div>
      </section>

      <!-- Los tipos -->
      <p v-if="!types.length" class="m-0 text-sm text-slate-500">
        {{ t('TYPES.EMPTY') }}
      </p>
      <article
        v-for="type in types"
        :key="type.id"
        class="p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      >
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h3 class="m-0 text-base font-semibold">
            {{ type.name }}
            <span
              v-if="!type.active"
              class="ml-1 text-xs font-normal text-slate-500"
            >
              · {{ t('TYPES.INACTIVE') }}
            </span>
          </h3>
          <div v-if="canEdit" class="flex gap-1">
            <woot-button
              size="small"
              variant="smooth"
              color-scheme="secondary"
              @click="editing = type"
            >
              {{ t('TYPES.EDIT') }}
            </woot-button>
            <woot-button
              size="small"
              variant="clear"
              color-scheme="alert"
              @click="remove(type)"
            >
              {{ t('TYPES.DELETE') }}
            </woot-button>
          </div>
        </div>
        <p class="m-0 mt-1 text-sm text-slate-600 dark:text-slate-300">
          {{ type.identifier_label }} · {{ meterLabel(type.meter_unit) }} ·
          {{ type.technician_label }} ·
          {{ t('TYPES.ASSETS', { n: type.assets_count }) }}
        </p>
        <p
          v-if="type.fields.length"
          class="m-0 mt-1 text-xs text-slate-500 dark:text-slate-400"
        >
          {{ t('TYPES.FORM.FIELDS') }}:
          {{ type.fields.map(f => f.label).join(', ') }}
        </p>
        <p
          v-if="type.intake_items.length"
          class="m-0 mt-1 text-xs text-slate-500 dark:text-slate-400"
        >
          {{ t('TYPES.FORM.INTAKE') }}:
          {{ type.intake_items.map(i => i.label).join(', ') }}
        </p>
      </article>
    </div>

    <EquipmentTypeForm
      v-if="editing"
      :type="editing.id ? editing : null"
      @saved="saved"
      @close="editing = null"
    />
  </div>
</template>
