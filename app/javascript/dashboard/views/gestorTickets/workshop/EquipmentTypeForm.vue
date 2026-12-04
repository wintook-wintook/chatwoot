<!--
  Plan-Servicio-Taller-Equipos T1 — alta / edición de un tipo de equipo: palabras (nombre, plural, identificador,
  técnico), medidor de uso, datos propios del equipo y la hoja de recepción (lo que se revisa al recibirlo).
-->
<script>
import { useAlert } from 'dashboard/composables';
import EquipmentTypesAPI from 'dashboard/api/equipmentTypes';

const FIELD_TYPES = ['text', 'number', 'date', 'list'];
const INTAKE_KINDS = ['yes_no', 'level', 'text', 'photo'];

const rows = (list, kindKey) =>
  (list || []).map(row => ({
    key: row.key || '',
    label: row.label || '',
    [kindKey]: row[kindKey],
    required: !!row.required,
    options: (row.options || []).join(', '),
  }));

export default {
  name: 'EquipmentTypeForm',
  props: {
    type: { type: Object, default: null },
  },
  emits: ['saved', 'close'],
  data() {
    const t = this.type || {};
    return {
      FIELD_TYPES,
      INTAKE_KINDS,
      form: {
        name: t.name || '',
        plural: t.plural || '',
        identifier_label: t.identifier_label || '',
        meter_unit: t.meter_unit || '',
        technician_label: t.technician_label || '',
        active: t.active !== false,
      },
      fields: rows(t.fields, 'type'),
      items: rows(t.intake_items, 'kind'),
      saving: false,
    };
  },
  methods: {
    t(key, params) {
      return this.$t(`WORKSHOP.TYPES.FORM.${key}`, params);
    },
    payload(list, kindKey) {
      return list
        .filter(row => row.label.trim())
        .map(row => ({
          key: row.key,
          label: row.label.trim(),
          [kindKey]: row[kindKey],
          required: row.required,
          options: row.options
            .split(',')
            .map(o => o.trim())
            .filter(Boolean),
        }));
    },
    async save() {
      this.saving = true;
      const data = {
        ...this.form,
        fields: this.payload(this.fields, 'type'),
        intake_items: this.payload(this.items, 'kind'),
      };
      try {
        const { data: res } = this.type
          ? await EquipmentTypesAPI.update(this.type.id, data)
          : await EquipmentTypesAPI.create(data);
        useAlert(this.$t('WORKSHOP.TYPES.SAVED'));
        this.$emit('saved', res.equipment_type);
      } catch (error) {
        useAlert(
          error?.response?.data?.error || this.$t('WORKSHOP.TYPES.ERROR')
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
      :header-title="type ? type.name : $t('WORKSHOP.TYPES.NEW')"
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
          {{ t('METER') }}
          <select v-model="form.meter_unit">
            <option value="">{{ t('METER_NONE') }}</option>
            <option value="km">{{ t('METER_KM') }}</option>
            <option value="horas">{{ t('METER_HOURS') }}</option>
          </select>
        </label>
        <label>
          {{ t('TECHNICIAN') }}
          <input
            v-model="form.technician_label"
            type="text"
            required
            :placeholder="t('TECHNICIAN_PLACEHOLDER')"
          />
        </label>
        <label class="flex items-center gap-2 mt-6">
          <input v-model="form.active" type="checkbox" class="!m-0" />
          {{ t('ACTIVE') }}
        </label>
      </div>

      <section class="mt-2">
        <h3 class="m-0 text-sm font-semibold">{{ t('FIELDS') }}</h3>
        <p class="m-0 mb-1 text-xs text-slate-500">{{ t('FIELDS_HINT') }}</p>
        <div
          v-for="(row, i) in fields"
          :key="`f${i}`"
          class="flex flex-wrap items-center gap-2 py-1"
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
          <woot-button
            variant="clear"
            color-scheme="secondary"
            size="small"
            icon="delete"
            @click="fields.splice(i, 1)"
          />
        </div>
        <woot-button
          variant="link"
          size="small"
          icon="add"
          @click="fields.push({ label: '', type: 'text', options: '' })"
        >
          {{ t('ADD_FIELD') }}
        </woot-button>
      </section>

      <section class="mt-2">
        <h3 class="m-0 text-sm font-semibold">{{ t('INTAKE') }}</h3>
        <p class="m-0 mb-1 text-xs text-slate-500">{{ t('INTAKE_HINT') }}</p>
        <div
          v-for="(row, i) in items"
          :key="`i${i}`"
          class="flex flex-wrap items-center gap-2 py-1"
        >
          <input
            v-model="row.label"
            type="text"
            class="!mb-0 flex-1 min-w-[8rem]"
            :placeholder="t('LABEL')"
          />
          <select v-model="row.kind" class="!mb-0 w-40">
            <option v-for="k in INTAKE_KINDS" :key="k" :value="k">
              {{ t(`INTAKE_KINDS.${k}`) }}
            </option>
          </select>
          <label class="flex items-center gap-1 text-xs">
            <input v-model="row.required" type="checkbox" class="!m-0" />
            {{ t('REQUIRED') }}
          </label>
          <woot-button
            variant="clear"
            color-scheme="secondary"
            size="small"
            icon="delete"
            @click="items.splice(i, 1)"
          />
        </div>
        <woot-button
          variant="link"
          size="small"
          icon="add"
          @click="
            items.push({
              label: '',
              kind: 'yes_no',
              required: false,
              options: '',
            })
          "
        >
          {{ t('ADD_ITEM') }}
        </woot-button>
      </section>

      <div class="flex justify-end gap-2 mt-2">
        <button type="button" class="button clear" @click="$emit('close')">
          {{ $t('MAINTENANCE.CANCEL') }}
        </button>
        <woot-submit-button
          :button-text="$t('MAINTENANCE.SAVE')"
          :loading="saving"
        />
      </div>
    </form>
  </woot-modal>
</template>
