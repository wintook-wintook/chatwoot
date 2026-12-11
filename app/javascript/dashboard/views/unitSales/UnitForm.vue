<!--
  Plan-Venta-Unidades U1 — alta / edición de una unidad: su tipo, clave, estado, precio, los campos de su tipo, dónde
  está, dueño (consignación), fotos con portada y descripción. Al crearla se queda abierta para agregarle fotos.
-->
<script>
import { useAlert } from 'dashboard/composables';
import InventoryUnitsAPI from 'dashboard/api/inventoryUnits';
import ContactPicker from 'dashboard/views/gestorTickets/ContactPicker.vue';

const STATUSES = ['available', 'reserved', 'sold', 'unavailable'];
const CURRENCIES = ['MXN', 'USD'];

export default {
  name: 'UnitForm',
  components: { ContactPicker },
  props: {
    unit: { type: Object, default: null },
    types: { type: Array, required: true },
    defaultTypeId: { type: Number, default: null },
    canEdit: { type: Boolean, default: false },
  },
  emits: ['saved', 'deleted', 'close'],
  data() {
    return {
      STATUSES,
      CURRENCIES,
      current: this.unit,
      form: this.formFrom(this.unit),
      owner: this.unit?.owner || null,
      saving: false,
      uploading: false,
    };
  },
  computed: {
    type() {
      return this.types.find(t => t.id === Number(this.form.unit_type_id));
    },
    activeTypes() {
      return this.types.filter(
        t => t.active || t.id === this.form.unit_type_id
      );
    },
    // El título que se arma solo (mismo criterio que InventoryUnit#auto_title).
    autoTitle() {
      if (!this.type) return '';
      const parts = this.type.fields
        .filter(field => field.title)
        .map(field => {
          const value = this.form.values[field.key];
          if (value === '' || value === null || value === undefined) return '';
          return [field.prefix, value, field.suffix].filter(Boolean).join(' ');
        })
        .filter(Boolean);
      return parts.join(' ') || this.form.code;
    },
    photos() {
      return this.current?.photos || [];
    },
    header() {
      if (this.current) return this.current.title;
      return this.$t('UNIT_SALES.INVENTORY.NEW_OF', {
        name: this.type?.name || '',
      });
    },
  },
  watch: {
    'form.unit_type_id': { immediate: true, handler: 'ensureValues' },
  },
  methods: {
    t(key, params) {
      return this.$t(`UNIT_SALES.FORM.${key}`, params);
    },
    // Vue 2: cada campo del tipo tiene que existir en values para que el v-model responda.
    ensureValues() {
      (this.type?.fields || []).forEach(field => {
        if (!(field.key in this.form.values))
          this.$set(this.form.values, field.key, '');
      });
    },
    formFrom(unit) {
      const u = unit || {};
      return {
        unit_type_id: u.unit_type_id || this.defaultTypeId || this.types[0]?.id,
        code: u.code || '',
        custom_title: u.custom_title || '',
        status: u.status || 'available',
        price: u.price ?? '',
        currency: u.currency || 'MXN',
        location: u.location || '',
        map_url: u.map_url || '',
        listed_on: u.listed_on || '',
        description: u.description || '',
        values: { ...(u.values || {}) },
      };
    },
    payload() {
      return {
        ...this.form,
        price: this.form.price === '' ? null : this.form.price,
        listed_on: this.form.listed_on || null,
        owner_contact_id: this.owner?.id || null,
      };
    },
    async save() {
      this.saving = true;
      try {
        const created = !this.current;
        const { data } = created
          ? await InventoryUnitsAPI.create(this.payload())
          : await InventoryUnitsAPI.update(this.current.id, this.payload());
        this.current = data.inventory_unit;
        this.form = this.formFrom(this.current);
        this.ensureValues();
        useAlert(created ? this.t('CREATED') : this.t('SAVED'));
        this.$emit('saved', this.current);
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('ERROR'));
      } finally {
        this.saving = false;
      }
    },
    async remove() {
      const question = this.t('DELETE_CONFIRM', { title: this.current.title });
      // eslint-disable-next-line no-alert
      if (!window.confirm(question)) return;
      await InventoryUnitsAPI.remove(this.current.id);
      this.$emit('deleted', this.current);
    },
    async upload(event) {
      const files = Array.from(event.target.files || []);
      event.target.value = '';
      if (!files.length) return;
      this.uploading = true;
      try {
        const { data } = await InventoryUnitsAPI.addPhotos(
          this.current.id,
          files
        );
        this.photosChanged(data.inventory_unit);
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('ERROR'));
      } finally {
        this.uploading = false;
      }
    },
    async removePhoto(photo) {
      const { data } = await InventoryUnitsAPI.removePhoto(
        this.current.id,
        photo.id
      );
      this.photosChanged(data.inventory_unit);
    },
    async makeCover(photo) {
      const { data } = await InventoryUnitsAPI.coverPhoto(
        this.current.id,
        photo.id
      );
      this.photosChanged(data.inventory_unit);
    },
    photosChanged(unit) {
      this.current = unit;
      this.$emit('saved', unit);
    },
  },
};
</script>

<template>
  <woot-modal show :on-close="() => $emit('close')" size="medium">
    <woot-modal-header :header-title="header" />
    <form class="flex flex-col w-full gap-2 px-8 pb-6" @submit.prevent="save">
      <fieldset :disabled="!canEdit" class="grid grid-cols-2 gap-3">
        <label v-if="!current && activeTypes.length > 1">
          {{ t('TYPE') }}
          <select v-model.number="form.unit_type_id" required>
            <option v-for="item in activeTypes" :key="item.id" :value="item.id">
              {{ item.name }}
            </option>
          </select>
        </label>
        <label>
          {{ type ? type.identifier_label : t('CODE') }}
          <input v-model="form.code" type="text" />
        </label>
        <label>
          {{ t('STATUS') }}
          <select v-model="form.status">
            <option v-for="s in STATUSES" :key="s" :value="s">
              {{ $t(`UNIT_SALES.STATUS.${s}`) }}
            </option>
          </select>
          <span
            v-if="current && current.sold_on"
            class="text-xs text-slate-500"
          >
            {{ t('SOLD_ON', { date: current.sold_on }) }}
          </span>
        </label>
        <div class="flex gap-2">
          <label class="flex-1">
            {{ t('PRICE') }}
            <input v-model="form.price" type="number" min="0" step="0.01" />
          </label>
          <label class="w-24">
            {{ t('CURRENCY') }}
            <select v-model="form.currency">
              <option v-for="c in CURRENCIES" :key="c" :value="c">
                {{ c }}
              </option>
            </select>
          </label>
        </div>

        <template v-if="type">
          <label v-for="field in type.fields" :key="field.key">
            {{ field.label }}{{ field.required ? ' *' : '' }}
            <select
              v-if="field.type === 'list'"
              v-model="form.values[field.key]"
              :required="field.required"
            >
              <option value="">{{ t('SELECT') }}</option>
              <option v-for="o in field.options" :key="o" :value="o">
                {{ o }}
              </option>
            </select>
            <input
              v-else
              v-model="form.values[field.key]"
              :type="
                field.type === 'number'
                  ? 'number'
                  : field.type === 'date'
                  ? 'date'
                  : 'text'
              "
              :step="field.type === 'number' ? 'any' : undefined"
              :required="field.required"
            />
          </label>
        </template>

        <label class="col-span-2">
          {{ t('TITLE') }}
          <input
            v-model="form.custom_title"
            type="text"
            maxlength="160"
            :placeholder="autoTitle"
          />
          <span class="text-xs text-slate-500">{{ t('TITLE_HINT') }}</span>
        </label>
        <label>
          {{ type ? type.location_label : '' }}
          <input v-model="form.location" type="text" />
        </label>
        <label>
          {{ t('MAP_URL') }}
          <input v-model="form.map_url" type="url" />
        </label>
        <label>
          {{ t('LISTED_ON') }}
          <input v-model="form.listed_on" type="date" />
        </label>
        <div>
          <span class="text-sm">{{ t('OWNER') }}</span>
          <ContactPicker v-model="owner" />
        </div>
        <label class="col-span-2">
          {{ t('DESCRIPTION') }}
          <textarea v-model="form.description" rows="3" />
        </label>
      </fieldset>

      <section class="mt-1">
        <h3 class="m-0 text-sm font-semibold">{{ t('PHOTOS') }}</h3>
        <p v-if="!current" class="m-0 text-xs text-slate-500">
          {{ t('PHOTOS_AFTER_SAVE') }}
        </p>
        <template v-else>
          <p class="m-0 mb-2 text-xs text-slate-500">{{ t('PHOTOS_HINT') }}</p>
          <div class="flex flex-wrap gap-2">
            <figure
              v-for="photo in photos"
              :key="photo.id"
              class="relative w-28 m-0 overflow-hidden border rounded border-slate-100 dark:border-slate-700"
            >
              <img :src="photo.url" class="object-cover w-28 h-20" alt="" />
              <figcaption class="flex justify-between gap-1 p-1 text-xs">
                <span v-if="photo.cover" class="text-green-700">
                  {{ t('COVER') }}
                </span>
                <button
                  v-else-if="canEdit"
                  type="button"
                  class="text-woot-600"
                  @click="makeCover(photo)"
                >
                  {{ t('MAKE_COVER') }}
                </button>
                <button
                  v-if="canEdit"
                  type="button"
                  class="text-red-600"
                  @click="removePhoto(photo)"
                >
                  {{ t('REMOVE_PHOTO') }}
                </button>
              </figcaption>
            </figure>
          </div>
          <label
            v-if="canEdit"
            class="inline-flex items-center gap-1 mt-2 text-sm cursor-pointer text-woot-600"
          >
            <input
              type="file"
              accept="image/png,image/jpeg,image/webp"
              multiple
              class="hidden"
              :disabled="uploading"
              @change="upload"
            />
            {{ uploading ? '…' : `+ ${t('ADD_PHOTOS')}` }}
          </label>
        </template>
      </section>

      <div class="flex items-center justify-between gap-2 mt-2">
        <woot-button
          v-if="current && canEdit"
          variant="clear"
          color-scheme="alert"
          size="small"
          type="button"
          @click="remove"
        >
          {{ t('DELETE') }}
        </woot-button>
        <span v-else />
        <div class="flex gap-2">
          <button type="button" class="button clear" @click="$emit('close')">
            {{ t('CANCEL') }}
          </button>
          <woot-submit-button
            v-if="canEdit"
            :button-text="t('SAVE')"
            :loading="saving"
          />
        </div>
      </div>
    </form>
  </woot-modal>
</template>
