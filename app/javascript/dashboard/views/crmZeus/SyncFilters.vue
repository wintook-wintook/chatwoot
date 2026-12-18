<!--
  CrmZeus S2 — filtros de la sincronización de artículos, como la pantalla syncUM de
  master2: fecha de última sincronización, Todos / Los primeros N / Código y la
  Clasificación 1 (solo CONTPAQi; se lee del ERP al abrir la pestaña).
-->
<script>
import CrmCatalogs from 'dashboard/api/crmCatalogs';
import { errorMessage } from './crmHelpers';

export default {
  name: 'CrmSyncFilters',
  props: {
    // { date, mode: 'all' | 'first' | 'code', limit, code, classificationId }
    value: { type: Object, required: true },
    disabled: { type: Boolean, default: false },
    // S3: los clientes no tienen el filtro por clasificación (no se lee del ERP).
    withClassification: { type: Boolean, default: true },
  },
  data() {
    return { classification: null, error: '' };
  },
  async mounted() {
    if (!this.withClassification) return;
    try {
      const { data } = await CrmCatalogs.syncArticleFilters();
      this.classification = data.classification;
    } catch (error) {
      const body = (error.response && error.response.data) || {};
      if (body.company_mismatch) this.$emit('mismatch', body.message);
      else this.error = errorMessage(error, this.$t('CRM_ZEUS.ERROR'));
    }
  },
  methods: {
    set(changes) {
      this.$emit('input', { ...this.value, ...changes });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-2 text-sm text-slate-700 dark:text-slate-200">
    <p v-if="error" class="m-0 text-red-600">{{ error }}</p>
    <label
      v-if="classification && classification.values.length"
      class="flex items-center gap-2 m-0"
    >
      {{ classification.name || $t('CRM_ZEUS.SYNC.FILTERS.CLASSIFICATION') }}
      <select
        class="!mb-0 !w-60"
        :value="value.classificationId"
        :disabled="disabled"
        @change="set({ classificationId: $event.target.value })"
      >
        <option value="">
          {{ $t('CRM_ZEUS.SYNC.FILTERS.ALL_CLASSIFICATIONS') }}
        </option>
        <option
          v-for="item in classification.values"
          :key="item.erp_id"
          :value="item.erp_id"
        >
          {{ item.name }}
        </option>
      </select>
    </label>
    <label
      class="flex items-center gap-2 m-0"
      :title="$t('CRM_ZEUS.SYNC.FILTERS.DATE_HINT')"
    >
      {{ $t('CRM_ZEUS.SYNC.FILTERS.DATE') }}
      <input
        type="date"
        class="!mb-0 !w-40"
        :value="value.date"
        :disabled="disabled || value.mode === 'code'"
        @input="set({ date: $event.target.value })"
      />
    </label>
    <div class="flex flex-wrap items-center gap-x-6 gap-y-2">
      <label class="flex items-center gap-2 m-0">
        <input
          type="radio"
          class="!m-0"
          :checked="value.mode === 'all'"
          :disabled="disabled"
          @change="set({ mode: 'all' })"
        />
        {{ $t('CRM_ZEUS.SYNC.FILTERS.ALL') }}
      </label>
      <label class="flex items-center gap-2 m-0">
        <input
          type="radio"
          class="!m-0"
          :checked="value.mode === 'first'"
          :disabled="disabled"
          @change="set({ mode: 'first' })"
        />
        {{ $t('CRM_ZEUS.SYNC.FILTERS.FIRST') }}
        <input
          type="number"
          min="1"
          class="!mb-0 !w-24"
          :value="value.limit"
          :disabled="disabled"
          @input="set({ mode: 'first', limit: $event.target.value })"
        />
        {{ $t('CRM_ZEUS.SYNC.FILTERS.RECORDS') }}
      </label>
      <label class="flex items-center gap-2 m-0">
        <input
          type="radio"
          class="!m-0"
          :checked="value.mode === 'code'"
          :disabled="disabled"
          @change="set({ mode: 'code' })"
        />
        {{ $t('CRM_ZEUS.SYNC.FILTERS.CODE') }}
        <input
          type="text"
          class="!mb-0 !w-48"
          :value="value.code"
          :disabled="disabled"
          @input="set({ mode: 'code', code: $event.target.value })"
        />
      </label>
    </div>
  </div>
</template>
