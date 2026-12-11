<!--
  Plan-Venta-Unidades U1 — Catálogos › Tipos de unidad: las plantillas (Auto, Lote, Propiedad, Equipo: el usuario
  agrega las que venda) y los tipos de la cuenta con sus palabras y sus campos. Mismo patrón que Tipos de equipo del
  Taller. Ruta: unit-types.
-->
<script>
import { useAlert } from 'dashboard/composables';
import UnitTypesAPI from 'dashboard/api/unitTypes';
import UnitTypeForm from './UnitTypeForm.vue';

export default {
  name: 'UnitTypes',
  components: { UnitTypeForm },
  data() {
    return {
      types: [],
      presets: [],
      canEdit: false,
      loading: true,
      editing: null,
      adding: null,
    };
  },
  computed: {
    added() {
      return this.types.map(t => t.preset).filter(Boolean);
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`UNIT_SALES.TYPES.${key}`, params);
    },
    async load() {
      try {
        const { data } = await UnitTypesAPI.list();
        this.types = data.unit_types;
        this.presets = data.presets;
        this.canEdit = data.can_edit;
      } finally {
        this.loading = false;
      }
    },
    async addPreset(preset) {
      this.adding = preset.preset;
      try {
        await UnitTypesAPI.addPreset(preset.preset);
        useAlert(this.t('SAVED'));
        await this.load();
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('ERROR'));
      } finally {
        this.adding = null;
      }
    },
    async remove(type) {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t('DELETE_CONFIRM', { name: type.name })))
        return;
      await UnitTypesAPI.remove(type.id);
      this.load();
    },
    saved() {
      this.editing = null;
      this.load();
    },
    words(type) {
      return this.t('WORDS', {
        identifier: type.identifier_label,
        visit: type.visit_label,
        location: type.location_label,
      });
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
          {{ t('TITLE') }}
        </h1>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{ t('SUBTITLE') }}
        </p>
      </div>
      <div class="flex gap-2">
        <router-link
          v-if="types.length"
          class="self-center text-sm text-woot-600"
          :to="{ name: 'unit_inventory' }"
        >
          {{ `${t('GO_INVENTORY')} →` }}
        </router-link>
        <woot-button v-if="canEdit" icon="add" @click="editing = {}">
          {{ t('NEW') }}
        </woot-button>
      </div>
    </header>

    <div v-if="!loading" class="flex flex-col gap-4 px-6 pb-8 max-w-4xl">
      <section
        class="p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      >
        <h2 class="m-0 text-base font-semibold">{{ t('PRESETS') }}</h2>
        <p class="m-0 mb-2 text-sm text-slate-600 dark:text-slate-300">
          {{ t('PRESETS_HINT') }}
        </p>
        <div
          v-for="preset in presets"
          :key="preset.preset"
          class="flex flex-wrap items-center gap-2 py-2 border-t border-slate-100 dark:border-slate-700"
        >
          <div class="flex-1 min-w-[12rem]">
            <p class="m-0 text-sm font-medium">{{ preset.plural }}</p>
            <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
              {{ words(preset) }} ·
              {{ preset.fields.map(f => f.label).join(', ') }}
            </p>
          </div>
          <span
            v-if="added.includes(preset.preset)"
            class="text-sm text-green-700"
          >
            {{ t('ADDED') }}
          </span>
          <woot-button
            v-else-if="canEdit"
            size="small"
            variant="smooth"
            icon="add"
            :is-loading="adding === preset.preset"
            @click="addPreset(preset)"
          >
            {{ t('ADD') }}
          </woot-button>
        </div>
      </section>

      <p v-if="!types.length" class="m-0 text-sm text-slate-500">
        {{ t('EMPTY') }}
      </p>
      <article
        v-for="type in types"
        :key="type.id"
        class="p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      >
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h3 class="m-0 text-base font-semibold">
            {{ type.name }} / {{ type.plural_name }}
            <span
              v-if="!type.active"
              class="ml-1 text-xs font-normal text-slate-500"
            >
              · {{ t('INACTIVE') }}
            </span>
          </h3>
          <div v-if="canEdit" class="flex gap-1">
            <woot-button
              size="small"
              variant="smooth"
              color-scheme="secondary"
              @click="editing = type"
            >
              {{ t('EDIT') }}
            </woot-button>
            <woot-button
              size="small"
              variant="clear"
              color-scheme="alert"
              @click="remove(type)"
            >
              {{ t('DELETE') }}
            </woot-button>
          </div>
        </div>
        <p class="m-0 mt-1 text-sm text-slate-600 dark:text-slate-300">
          {{ words(type) }} · {{ t('UNITS', { n: type.units_count }) }}
        </p>
        <p
          v-if="type.fields.length"
          class="m-0 mt-1 text-xs text-slate-500 dark:text-slate-400"
        >
          {{ t('FORM.FIELDS') }}:
          {{ type.fields.map(f => f.label).join(', ') }}
        </p>
      </article>
    </div>

    <UnitTypeForm
      v-if="editing"
      :type="editing.id ? editing : null"
      @saved="saved"
      @close="editing = null"
    />
  </div>
</template>
