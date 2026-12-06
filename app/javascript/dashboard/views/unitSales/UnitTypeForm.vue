<!--
  Plan-Venta-Unidades U1 — alta / edición de un tipo de unidad: sus palabras (nombre, plural, clave, visita, dónde
  está) y sus campos con tipo; los marcados «En el título» arman el nombre de la unidad, con lo que va antes y después
  («Mz 3», «160 m²»).
-->
<script>
import { useAlert } from 'dashboard/composables';
import UnitTypesAPI from 'dashboard/api/unitTypes';

const FIELD_TYPES = ['text', 'number', 'date', 'list'];

const toRows = list =>
  (list || []).map(row => ({
    key: row.key || '',
    label: row.label || '',
    type: row.type || 'text',
    required: !!row.required,
    title: !!row.title,
    prefix: row.prefix || '',
    suffix: row.suffix || '',
    options: (row.options || []).join(', '),
    // «Pick up = troca, picop; SUV = camioneta»
    aliases: Object.entries(row.aliases || {})
      .map(([value, words]) => `${value} = ${[].concat(words).join(', ')}`)
      .join('; '),
  }));

// «Pick up = troca, picop; SUV = camioneta» → { 'Pick up': 'troca, picop', SUV: 'camioneta' }
const parseAliases = text =>
  Object.fromEntries(
    text
      .split(';')
      .map(part => part.split('='))
      .filter(
        ([value, words]) => value && value.trim() && words && words.trim()
      )
      .map(([value, words]) => [value.trim(), words.trim()])
  );

export default {
  name: 'UnitTypeForm',
  props: {
    type: { type: Object, default: null },
  },
  emits: ['saved', 'close'],
  data() {
    const t = this.type || {};
    return {
      FIELD_TYPES,
      form: {
        name: t.name || '',
        plural: t.plural || '',
        identifier_label: t.identifier_label || '',
        visit_label: t.visit_label || '',
        location_label: t.location_label || '',
        active: t.active !== false,
        aliases: (t.aliases || []).join(', '),
      },
      fields: toRows(t.fields),
      saving: false,
    };
  },
  methods: {
    t(key, params) {
      return this.$t(`UNIT_SALES.TYPES.FORM.${key}`, params);
    },
    payload() {
      return this.fields
        .filter(row => row.label.trim())
        .map(row => ({
          key: row.key,
          label: row.label.trim(),
          type: row.type,
          required: row.required,
          title: row.title,
          prefix: row.title ? row.prefix : '',
          suffix: row.title ? row.suffix : '',
          options: row.options
            .split(',')
            .map(o => o.trim())
            .filter(Boolean),
          aliases: parseAliases(row.aliases || ''),
        }));
    },
    addField() {
      this.fields.push({
        key: '',
        label: '',
        type: 'text',
        required: false,
        title: false,
        prefix: '',
        suffix: '',
        options: '',
        aliases: '',
      });
    },
    async save() {
      this.saving = true;
      const data = { ...this.form, fields: this.payload() };
      try {
        const { data: res } = this.type
          ? await UnitTypesAPI.update(this.type.id, data)
          : await UnitTypesAPI.create(data);
        useAlert(this.$t('UNIT_SALES.TYPES.SAVED'));
        this.$emit('saved', res.unit_type);
      } catch (error) {
        useAlert(
          error?.response?.data?.error || this.$t('UNIT_SALES.TYPES.ERROR')
        );
      } finally {
        this.saving = false;
      }
    },
  },
};
</script>

<template>
  <woot-modal show :on-close="() => $emit('close')" size="medium">
    <woot-modal-header
      :header-title="type ? type.name : $t('UNIT_SALES.TYPES.NEW')"
    />
    <form class="flex flex-col w-full gap-2 px-8 pb-6" @submit.prevent="save">
      <div class="grid grid-cols-2 gap-3">
        <label>
          {{ t('NAME') }}
          <input
            v-model="form.name"
            type="text"
            required
            :placeholder="t('NAME_PLACEHOLDER')"
          />
        </label>
        <label>
          {{ t('PLURAL') }}
          <input v-model="form.plural" type="text" />
        </label>
        <label>
          {{ t('IDENTIFIER') }}
          <input
            v-model="form.identifier_label"
            type="text"
            required
            :placeholder="t('IDENTIFIER_PLACEHOLDER')"
          />
        </label>
        <label>
          {{ t('VISIT') }}
          <input
            v-model="form.visit_label"
            type="text"
            required
            :placeholder="t('VISIT_PLACEHOLDER')"
          />
        </label>
        <label>
          {{ t('LOCATION') }}
          <input
            v-model="form.location_label"
            type="text"
            required
            :placeholder="t('LOCATION_PLACEHOLDER')"
          />
        </label>
        <label class="flex items-center gap-2 mt-6">
          <input v-model="form.active" type="checkbox" class="!m-0" />
          {{ t('ACTIVE') }}
        </label>
        <label class="col-span-2">
          {{ t('ALIASES') }}
          <input
            v-model="form.aliases"
            type="text"
            :placeholder="t('ALIASES_PLACEHOLDER')"
          />
        </label>
      </div>

      <section class="mt-2">
        <h3 class="m-0 text-sm font-semibold">{{ t('FIELDS') }}</h3>
        <p class="m-0 mb-1 text-xs text-slate-500">{{ t('FIELDS_HINT') }}</p>
        <div
          v-for="(row, i) in fields"
          :key="`f${i}`"
          class="flex flex-wrap items-center gap-2 py-1 border-b border-slate-50 dark:border-slate-700"
        >
          <input
            v-model="row.label"
            type="text"
            class="!mb-0 flex-1 min-w-[8rem]"
            :placeholder="t('LABEL')"
          />
          <select v-model="row.type" class="!mb-0 w-28">
            <option v-for="k in FIELD_TYPES" :key="k" :value="k">
              {{ t(`FIELD_TYPES.${k}`) }}
            </option>
          </select>
          <input
            v-if="row.type === 'list'"
            v-model="row.options"
            type="text"
            class="!mb-0 w-48"
            :placeholder="t('OPTIONS')"
          />
          <input
            v-if="row.type !== 'number' && row.type !== 'date'"
            v-model="row.aliases"
            type="text"
            class="!mb-0 w-full"
            :placeholder="t('VALUE_ALIASES')"
          />
          <label class="flex items-center gap-1 text-xs">
            <input v-model="row.title" type="checkbox" class="!m-0" />
            {{ t('IN_TITLE') }}
          </label>
          <template v-if="row.title">
            <input
              v-model="row.prefix"
              type="text"
              class="!mb-0 w-16"
              :placeholder="t('PREFIX')"
            />
            <input
              v-model="row.suffix"
              type="text"
              class="!mb-0 w-16"
              :placeholder="t('SUFFIX')"
            />
          </template>
          <label class="flex items-center gap-1 text-xs">
            <input v-model="row.required" type="checkbox" class="!m-0" />
            {{ t('REQUIRED') }}
          </label>
          <woot-button
            variant="clear"
            color-scheme="secondary"
            size="small"
            icon="delete"
            @click="fields.splice(i, 1)"
          />
        </div>
        <woot-button variant="link" size="small" icon="add" @click="addField">
          {{ t('ADD_FIELD') }}
        </woot-button>
      </section>

      <div class="flex justify-end gap-2 mt-2">
        <button type="button" class="button clear" @click="$emit('close')">
          {{ $t('UNIT_SALES.FORM.CANCEL') }}
        </button>
        <woot-submit-button
          :button-text="$t('UNIT_SALES.FORM.SAVE')"
          :loading="saving"
        />
      </div>
    </form>
  </woot-modal>
</template>
