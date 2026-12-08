<!--
  Plan-Trabajo-Campo R4 — alta / edición de un equipo del cliente (marca,
  modelo, serie, ubicación, instalación y garantía).
  Plan-Servicio-Taller-Equipos T1 — con su tipo de equipo, su identificador (placas, núm. económico…) y los datos
  propios del tipo.
  2026-12-07: desde la organización (organizationId + contacts) se elige su contacto o «Sin contacto (de la empresa)»;
  al editar ahí también se cambia.
-->
<script>
import { useAlert } from 'dashboard/composables';
import CustomerAssetsAPI from 'dashboard/api/customerAssets';
import EquipmentTypesAPI from 'dashboard/api/equipmentTypes';

const FIELDS = [
  'name',
  'brand',
  'model',
  'serial',
  'location',
  'installed_on',
  'warranty_until',
  'notes',
  'equipment_type_id',
  'identifier',
];

export default {
  name: 'AssetForm',
  props: {
    contactId: { type: Number, default: null },
    asset: { type: Object, default: null },
    // Desde la organización: sus contactos para elegir (o ninguno).
    organizationId: { type: Number, default: null },
    contacts: { type: Array, default: null },
  },
  emits: ['saved', 'close'],
  data() {
    const source = this.asset || {};
    return {
      form: {
        ...Object.fromEntries(FIELDS.map(key => [key, source[key] || ''])),
        fields: { ...(source.fields || {}) },
      },
      contactPick: source.contact_id || this.contactId || '',
      types: [],
      saving: false,
    };
  },
  computed: {
    type() {
      return this.types.find(t => t.id === this.form.equipment_type_id) || null;
    },
  },
  async mounted() {
    try {
      const { data } = await EquipmentTypesAPI.list();
      this.types = data.equipment_types.filter(
        t => t.active || t.id === this.form.equipment_type_id
      );
    } catch {
      this.types = [];
    }
  },
  methods: {
    async save() {
      this.saving = true;
      try {
        const { data } = this.asset
          ? await CustomerAssetsAPI.update(this.asset.id, this.payload())
          : await CustomerAssetsAPI.create({
              ...this.payload(),
              organization_id: this.organizationId || undefined,
            });
        this.$emit('saved', data.customer_asset);
      } catch (error) {
        useAlert(error?.response?.data?.error || this.$t('MAINTENANCE.ERROR'));
      } finally {
        this.saving = false;
      }
    },
    // Desde la organización va el contacto elegido (vacío = de la empresa); desde el contacto, el del contacto.
    payload() {
      if (this.contacts)
        return { ...this.form, contact_id: this.contactPick || null };
      return this.asset
        ? this.form
        : { ...this.form, contact_id: this.contactId };
    },
    async retire() {
      try {
        const { data } = await CustomerAssetsAPI.update(this.asset.id, {
          active: false,
        });
        this.$emit('saved', data.customer_asset);
      } catch (error) {
        useAlert(error?.response?.data?.error || this.$t('MAINTENANCE.ERROR'));
      }
    },
  },
};
</script>

<template>
  <woot-modal show :on-close="() => $emit('close')" size="medium">
    <woot-modal-header
      :header-title="
        asset ? $t('MAINTENANCE.ASSET.EDIT') : $t('MAINTENANCE.ASSET.NEW')
      "
    />
    <form class="flex flex-col w-full gap-1 px-8 pb-6" @submit.prevent="save">
      <div v-if="types.length" class="grid grid-cols-2 gap-3">
        <label>
          {{ $t('WORKSHOP.ASSET.TYPE') }}
          <select v-model="form.equipment_type_id">
            <option value="">{{ $t('WORKSHOP.ASSET.NO_TYPE') }}</option>
            <option v-for="eq in types" :key="eq.id" :value="eq.id">
              {{ eq.name }}
            </option>
          </select>
        </label>
        <label>
          {{ type ? type.identifier_label : $t('WORKSHOP.ASSET.IDENTIFIER') }}
          <input v-model="form.identifier" type="text" />
        </label>
      </div>
      <div v-if="type && type.fields.length" class="grid grid-cols-3 gap-3">
        <label v-for="field in type.fields" :key="field.key">
          {{ field.label }}
          <select v-if="field.type === 'list'" v-model="form.fields[field.key]">
            <option v-for="o in field.options" :key="o" :value="o">
              {{ o }}
            </option>
          </select>
          <input
            v-else
            v-model="form.fields[field.key]"
            :type="
              field.type === 'number'
                ? 'number'
                : field.type === 'date'
                ? 'date'
                : 'text'
            "
          />
        </label>
      </div>
      <label v-if="contacts">
        {{ $t('MAINTENANCE.ASSET.CONTACT') }}
        <select v-model="contactPick">
          <option value="">{{ $t('MAINTENANCE.ASSET.NO_CONTACT') }}</option>
          <option v-for="c in contacts" :key="c.id" :value="c.id">
            {{ c.name }}
          </option>
        </select>
      </label>
      <label>
        {{ $t('MAINTENANCE.ASSET.NAME') }}
        <input
          v-model="form.name"
          type="text"
          required
          :placeholder="$t('MAINTENANCE.ASSET.NAME_PLACEHOLDER')"
        />
      </label>
      <div class="grid grid-cols-3 gap-3">
        <label>
          {{ $t('MAINTENANCE.ASSET.BRAND') }}
          <input v-model="form.brand" type="text" />
        </label>
        <label>
          {{ $t('MAINTENANCE.ASSET.MODEL') }}
          <input v-model="form.model" type="text" />
        </label>
        <label>
          {{ $t('MAINTENANCE.ASSET.SERIAL') }}
          <input v-model="form.serial" type="text" />
        </label>
      </div>
      <label>
        {{ $t('MAINTENANCE.ASSET.LOCATION') }}
        <input
          v-model="form.location"
          type="text"
          :placeholder="$t('MAINTENANCE.ASSET.LOCATION_PLACEHOLDER')"
        />
      </label>
      <div class="grid grid-cols-2 gap-3">
        <label>
          {{ $t('MAINTENANCE.ASSET.INSTALLED_ON') }}
          <input v-model="form.installed_on" type="date" />
        </label>
        <label>
          {{ $t('MAINTENANCE.ASSET.WARRANTY_UNTIL') }}
          <input v-model="form.warranty_until" type="date" />
        </label>
      </div>
      <label>
        {{ $t('MAINTENANCE.NOTES') }}
        <textarea v-model="form.notes" rows="2" />
      </label>
      <div class="flex items-center justify-between gap-2 mt-2">
        <button
          v-if="asset && asset.active"
          type="button"
          class="button clear alert"
          @click="retire"
        >
          {{ $t('MAINTENANCE.ASSET.RETIRE') }}
        </button>
        <span v-else />
        <div class="flex gap-2">
          <button type="button" class="button clear" @click="$emit('close')">
            {{ $t('MAINTENANCE.CANCEL') }}
          </button>
          <woot-submit-button
            :button-text="$t('MAINTENANCE.SAVE')"
            :loading="saving"
          />
        </div>
      </div>
    </form>
  </woot-modal>
</template>
