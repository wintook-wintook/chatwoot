<!--
  Plan-Venta-Unidades U1 — Inventario de unidades › Importar / exportar, de un tipo a la vez (UnitSales::Import).
  2026-12-17: se sube el Excel de la empresa tal cual (o un CSV de cualquier Excel). Antes de guardar se ve qué es cada
  columna (se puede cambiar), cuántas entrarían y los avisos; los renglones sin datos no crean unidades en blanco.
-->
<script>
import { useAlert } from 'dashboard/composables';
import InventoryUnitsAPI from 'dashboard/api/inventoryUnits';

const MAX_NOTICES = 20;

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
      reading: false,
      busy: false,
      error: '',
      preview: null,
      mapping: null,
      result: null,
      turn: 0,
    };
  },
  computed: {
    type() {
      return this.types.find(t => t.id === Number(this.typeId));
    },
    total() {
      return this.preview ? this.preview.created + this.preview.updated : 0;
    },
    ignored() {
      return this.preview.columns.filter(c => !c.target).length;
    },
    notices() {
      const from = this.result || this.preview || {};
      return [
        ...(from.errors || []).map(row => ({ ...row, bad: true })),
        ...(from.warnings || []),
      ];
    },
    shownNotices() {
      return this.notices.slice(0, MAX_NOTICES);
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`UNIT_SALES.IMPORT.${key}`, params);
    },
    async download() {
      const { data } = await InventoryUnitsAPI.exportXlsx(this.typeId);
      const url = URL.createObjectURL(data);
      const link = document.createElement('a');
      link.href = url;
      link.download = `${(
        this.type?.plural_name || 'unidades'
      ).toLowerCase()}.xlsx`;
      link.click();
      URL.revokeObjectURL(url);
    },
    pick(event) {
      this.file = event.target.files?.[0] || null;
      this.restart();
    },
    // Otro archivo u otro tipo: se vuelven a reconocer las columnas.
    restart() {
      this.mapping = null;
      this.result = null;
      this.preview = null;
      this.read();
    },
    // Qué reconoce y cuántas entrarían; si cambia de columna mientras lee, gana la última.
    async read() {
      this.error = '';
      this.turn += 1;
      if (!this.file) return;
      const { turn } = this;
      this.reading = true;
      try {
        const { data } = await InventoryUnitsAPI.importFile(
          this.typeId,
          this.file,
          { mapping: this.mapping, preview: true }
        );
        if (turn === this.turn) this.preview = data;
      } catch (error) {
        if (turn !== this.turn) return;
        this.preview = null;
        this.error = error?.response?.data?.error || this.t('ERROR');
      } finally {
        if (turn === this.turn) this.reading = false;
      }
    },
    // Un destino es de una sola columna: si ya lo tenía otra, esa se queda sin él.
    setTarget(column, target) {
      const mapping = {};
      this.preview.columns.forEach(c => {
        const own = c.index === column.index ? target : c.target;
        if (own && (c.index === column.index || own !== target))
          mapping[c.index] = own;
      });
      this.mapping = mapping;
      this.read();
    },
    async run() {
      this.busy = true;
      try {
        const { data } = await InventoryUnitsAPI.importFile(
          this.typeId,
          this.file,
          { mapping: this.mapping }
        );
        this.result = data;
        this.preview = null;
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
        <select v-model.number="typeId" @change="restart">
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
        <label class="mb-0">
          {{ t('FILE') }}
          <input
            type="file"
            accept=".xlsx,.csv,.txt,text/csv,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
            data-test="unit-file"
            @change="pick"
          />
        </label>
        <p v-if="reading && !preview" class="m-0 text-sm text-slate-500">
          {{ t('READING') }}
        </p>
        <p
          v-if="error"
          class="p-2 m-0 text-sm text-red-700 rounded bg-red-50 dark:bg-red-900/20 dark:text-red-200"
          data-test="unit-error"
        >
          {{ error }}
        </p>
        <template v-if="preview">
          <p class="m-0 text-sm font-medium">{{ t('COLUMNS') }}</p>
          <table class="w-full m-0 text-sm" data-test="unit-columns">
            <thead>
              <tr class="text-xs text-left text-slate-500">
                <th class="py-1 pr-2 font-medium">{{ t('COLUMN') }}</th>
                <th class="py-1 pr-2 font-medium">{{ t('SAMPLE') }}</th>
                <th class="py-1 font-medium">{{ t('TARGET') }}</th>
              </tr>
            </thead>
            <tbody>
              <tr
                v-for="column in preview.columns"
                :key="column.index"
                class="align-top border-t border-slate-100 dark:border-slate-700"
              >
                <td class="py-1.5 pr-2 font-medium">{{ column.header }}</td>
                <td class="py-1.5 pr-2 text-xs text-slate-500">
                  {{ column.samples.join(' · ') }}
                </td>
                <td class="py-1.5 w-56">
                  <select
                    class="!mb-0"
                    :class="column.target ? '' : 'text-slate-500'"
                    :value="column.target || ''"
                    :data-test="`unit-target-${column.index}`"
                    @change="setTarget(column, $event.target.value)"
                  >
                    <option value="">{{ t('IGNORE') }}</option>
                    <option
                      v-for="target in preview.targets"
                      :key="target.key"
                      :value="target.key"
                    >
                      {{ target.label }}
                    </option>
                  </select>
                  <span v-if="column.hint" class="block text-xs text-amber-700">
                    {{ column.hint }}
                  </span>
                </td>
              </tr>
            </tbody>
          </table>
          <p v-if="ignored" class="m-0 text-xs text-slate-500">
            {{ t('IGNORED', { n: ignored }) }}
          </p>
          <p class="m-0 text-sm font-medium" data-test="unit-summary">
            {{
              total
                ? t('SUMMARY', {
                    created: preview.created,
                    updated: preview.updated,
                  })
                : t('NOTHING')
            }}
            <span v-if="preview.skipped" class="font-normal text-slate-500">
              {{ t('SKIPPED', { n: preview.skipped }) }}
            </span>
          </p>
          <div>
            <woot-button
              size="small"
              :is-loading="busy"
              :disabled="!total || reading"
              data-test="unit-run"
              @click="run"
            >
              {{ t('RUN', { n: total }) }}
            </woot-button>
          </div>
        </template>
      </template>
      <p
        v-if="result"
        class="p-3 m-0 text-sm font-medium rounded bg-slate-50 dark:bg-slate-800"
        data-test="unit-result"
      >
        {{ t('RESULT', { created: result.created, updated: result.updated }) }}
        <span v-if="result.skipped" class="font-normal text-slate-500">
          {{ t('SKIPPED', { n: result.skipped }) }}
        </span>
      </p>
      <div v-if="notices.length">
        <p
          v-for="(row, i) in shownNotices"
          :key="i"
          class="m-0 mt-1 text-xs"
          :class="row.bad ? 'text-red-700' : 'text-amber-700'"
        >
          {{ t('LINE', { line: row.line, error: row.error }) }}
        </p>
        <p
          v-if="notices.length > shownNotices.length"
          class="m-0 mt-1 text-xs text-slate-500"
        >
          {{ t('MORE', { n: notices.length - shownNotices.length }) }}
        </p>
      </div>
    </div>
  </woot-modal>
</template>
