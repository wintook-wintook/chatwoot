<!--
  Plan-Venta-Unidades U1 — Inventario de unidades › Importar / exportar CSV, de un tipo a la vez (UnitSales::Csv):
  se descarga con las unidades (o la plantilla vacía con las columnas del tipo), se llena en Excel y se sube.
-->
<script>
import { useAlert } from 'dashboard/composables';
import InventoryUnitsAPI from 'dashboard/api/inventoryUnits';

export default {
  name: 'UnitImport',
  props: {
    types: { type: Array, required: true },
    defaultTypeId: { type: Number, default: null },
    canEdit: { type: Boolean, default: false },
  },
  emits: ['imported', 'close'],
  data() {
    return {
      typeId: this.defaultTypeId || this.types[0]?.id,
      file: null,
      busy: false,
      result: null,
    };
  },
  computed: {
    type() {
      return this.types.find(t => t.id === Number(this.typeId));
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`UNIT_SALES.IMPORT.${key}`, params);
    },
    async download() {
      const { data } = await InventoryUnitsAPI.exportCsv(this.typeId);
      const url = URL.createObjectURL(data);
      const link = document.createElement('a');
      link.href = url;
      link.download = `${(
        this.type?.plural_name || 'unidades'
      ).toLowerCase()}.csv`;
      link.click();
      URL.revokeObjectURL(url);
    },
    pick(event) {
      this.file = event.target.files?.[0] || null;
      this.result = null;
    },
    async run() {
      if (!this.file) return;
      this.busy = true;
      try {
        const { data } = await InventoryUnitsAPI.importCsv(
          this.typeId,
          this.file
        );
        this.result = data;
        this.$emit('imported');
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('ERROR'));
      } finally {
        this.busy = false;
      }
    },
  },
};
</script>

<template>
  <woot-modal show :on-close="() => $emit('close')" size="medium">
    <woot-modal-header :header-title="t('TITLE')" />
    <div class="flex flex-col w-full gap-3 px-8 pb-6">
      <label>
        {{ t('TYPE') }}
        <select v-model.number="typeId">
          <option v-for="item in types" :key="item.id" :value="item.id">
            {{ item.plural_name }}
          </option>
        </select>
      </label>
      <p class="m-0 text-sm">{{ t('STEP1') }}</p>
      <div>
        <woot-button
          size="small"
          variant="smooth"
          icon="arrow-download"
          @click="download"
        >
          {{ t('DOWNLOAD') }}
        </woot-button>
      </div>
      <template v-if="canEdit">
        <p class="m-0 text-sm">{{ t('STEP2') }}</p>
        <label>
          {{ t('FILE') }}
          <input type="file" accept=".csv,text/csv" @change="pick" />
        </label>
        <div>
          <woot-button
            size="small"
            :is-loading="busy"
            :disabled="!file"
            @click="run"
          >
            {{ t('RUN') }}
          </woot-button>
        </div>
      </template>
      <div
        v-if="result"
        class="p-3 text-sm rounded bg-slate-50 dark:bg-slate-800"
      >
        <p class="m-0 font-medium">
          {{
            t('RESULT', { created: result.created, updated: result.updated })
          }}
        </p>
        <p
          v-for="row in result.errors"
          :key="row.line"
          class="m-0 mt-1 text-xs text-red-700"
        >
          {{ t('LINE', { line: row.line, error: row.error }) }}
        </p>
      </div>
    </div>
  </woot-modal>
</template>
