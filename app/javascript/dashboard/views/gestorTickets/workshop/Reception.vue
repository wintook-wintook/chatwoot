<!--
  Plan-Servicio-Taller-Equipos T2 — Servicio › Recibir equipo (mostrador, celular o tableta):
  1. buscar el equipo por su identificador (placas, núm. económico, serie): si existe, trae a su dueño;
  2. si no, el cliente (buscar o nuevo) y el equipo con su tipo, marca, modelo y datos del tipo;
  3. la lectura del medidor, la hoja de recepción del tipo, la falla con sus palabras, fecha promesa, técnico,
     fotos y la firma del cliente;
  4. «Recibir y crear la orden» (Workshop::Reception) → abre la orden.
  Sin el taller activo o sin tipos de equipo no se recibe (2026-12-17): se avisa qué falta y dónde; la liga solo sale a
  quien puede editar el catálogo (can_edit). A un equipo registrado sin tipo se le pide elegirlo.
  Ruta: tickets/workshop/receive.
-->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import EquipmentTypesAPI from 'dashboard/api/equipmentTypes';
import WorkshopAPI from 'dashboard/api/workshop';
import ContactPicker from '../ContactPicker.vue';
import SignaturePad from '../../field/SignaturePad.vue';

const tomorrowAt6 = () => {
  const d = new Date();
  d.setDate(d.getDate() + 1);
  d.setHours(18, 0, 0, 0);
  const pad = n => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(
    d.getDate()
  )}T18:00`;
};

export default {
  name: 'WorkshopReception',
  components: { ContactPicker, SignaturePad },
  data() {
    return {
      loading: true,
      workshop: null,
      canEdit: false,
      types: [],
      identifier: '',
      searched: false,
      found: null,
      contact: null,
      newContact: false,
      contactForm: { name: '', phone_number: '' },
      asset: { equipment_type_id: null, brand: '', model: '', fields: {} },
      meter: '',
      answers: {},
      fault: '',
      promised: tomorrowAt6(),
      assigneeId: '',
      photos: [],
      signature: '',
      signedBy: '',
      saving: false,
    };
  },
  computed: {
    ...mapGetters({ agents: 'agents/getAgents' }),
    // Lo que falta para poder recibir: activar el taller o definir qué equipos recibe.
    missing() {
      if (!this.workshop) return 'NO_WORKSHOP';
      return this.types.length ? '' : 'NO_TYPES';
    },
    foundType() {
      return (
        (this.found &&
          this.types.find(t => t.id === this.found.equipment_type_id)) ||
        null
      );
    },
    // Ya está registrado pero sin tipo (o con uno que se quitó): hay que elegirlo.
    needsType() {
      return !!this.found && !this.foundType;
    },
    type() {
      return (
        this.foundType ||
        this.types.find(t => t.id === this.asset.equipment_type_id) ||
        null
      );
    },
    levels() {
      return this.$t('WORKSHOP.RECEPTION.LEVELS').split('|');
    },
    sheet() {
      return (this.type?.intake_items || []).filter(i => i.kind !== 'photo');
    },
    canSubmit() {
      // Un equipo de la empresa sin contacto: hay que decir quién lo trae.
      const hasContact = this.found
        ? this.found.contact_id || this.contact
        : this.contact || this.contactForm.name;
      const hasAsset = this.found || this.identifier.trim();
      return hasContact && hasAsset && !!this.type && !this.saving;
    },
  },
  mounted() {
    this.$store.dispatch('agents/get');
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`WORKSHOP.RECEPTION.${key}`, params);
    },
    async load() {
      try {
        const { data } = await EquipmentTypesAPI.list();
        this.workshop = data.workshop;
        this.canEdit = data.can_edit;
        this.types = data.equipment_types.filter(t => t.active);
        if (this.types.length === 1)
          this.asset.equipment_type_id = this.types[0].id;
      } finally {
        this.loading = false;
      }
    },
    async find() {
      if (!this.identifier.trim()) return;
      const { data } = await WorkshopAPI.lookup(this.identifier.trim());
      this.found = data.customer_asset;
      this.searched = true;
      if (this.found && !this.signedBy && this.found.contact_name)
        this.signedBy = this.found.contact_name;
    },
    reset() {
      this.found = null;
      this.searched = false;
    },
    onPhotos(event) {
      this.photos = Array.from(event.target.files || []).slice(0, 12);
    },
    formData() {
      const form = new FormData();
      const put = (key, value) => {
        if (value !== null && value !== undefined && value !== '')
          form.append(key, value);
      };
      if (this.found) {
        put('customer_asset_id', this.found.id);
        put(
          'contact_id',
          this.found.contact_id || (this.contact && this.contact.id)
        );
        if (this.needsType)
          put(
            'asset',
            JSON.stringify({ equipment_type_id: this.asset.equipment_type_id })
          );
      } else {
        if (this.contact) put('contact_id', this.contact.id);
        else put('contact', JSON.stringify(this.contactForm));
        put(
          'asset',
          JSON.stringify({ ...this.asset, identifier: this.identifier.trim() })
        );
      }
      put('meter_value', this.meter);
      put('answers', JSON.stringify(this.answers));
      put('reported_fault', this.fault);
      put(
        'promised_at',
        this.promised ? new Date(this.promised).toISOString() : ''
      );
      put('assignee_id', this.assigneeId);
      put('signature', this.signature);
      put('signed_by', this.signedBy);
      this.photos.forEach(file => form.append('photos[]', file));
      return form;
    },
    async submit() {
      this.saving = true;
      try {
        const { data } = await WorkshopAPI.receive(this.formData());
        useAlert(this.t('CREATED', { folio: data.folio }));
        const warranty = (data.warnings || []).find(w => w.warranty_of);
        if (warranty)
          useAlert(this.t('WARRANTY', { folio: warranty.warranty_of }));
        const lower = (data.warnings || []).find(w => w.lower_reading);
        if (lower) useAlert(lower.lower_reading);
        this.$router.push({
          name: 'gestorTickets_detail',
          params: { id: data.case_ticket_id },
        });
      } catch (error) {
        useAlert(error?.response?.data?.error || this.t('ERROR'));
      } finally {
        this.saving = false;
      }
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 w-full h-full overflow-auto bg-slate-25 dark:bg-slate-900"
  >
    <header class="px-4 pt-5 pb-3 sm:px-6">
      <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
        {{ t('TITLE') }}
      </h1>
      <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
        {{ t('SUBTITLE') }}
      </p>
    </header>

    <woot-loading-state v-if="loading" />
    <div v-else-if="missing" class="px-4 sm:px-6" data-test="missing">
      <div
        class="max-w-2xl p-4 bg-white border rounded-lg border-slate-100 dark:bg-slate-800 dark:border-slate-700"
      >
        <h2 class="m-0 mb-1 text-base font-semibold">
          {{ t(`${missing}.TITLE`) }}
        </h2>
        <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
          {{ canEdit ? t(`${missing}.EDITOR`) : t(`${missing}.OTHERS`) }}
        </p>
        <router-link
          v-if="canEdit"
          class="inline-block mt-2 text-sm font-medium text-woot-600"
          :to="{ name: 'workshop_equipment_types' }"
        >
          {{ `${t('GO_SETUP')} →` }}
        </router-link>
      </div>
    </div>

    <form
      v-else
      class="flex flex-col w-full max-w-2xl gap-4 px-4 pb-10 sm:px-6"
      @submit.prevent="submit"
    >
      <!-- 1. El equipo por su identificador -->
      <section class="p-4 bg-white rounded-lg shadow-sm dark:bg-slate-800">
        <label class="text-sm font-semibold">
          {{ type ? type.identifier_label : t('SEARCH') }}
          <div class="flex gap-2 mt-1">
            <input
              v-model="identifier"
              type="text"
              class="!mb-0 flex-1 uppercase"
              :placeholder="t('SEARCH')"
              @input="reset"
              @keydown.enter.prevent="find"
            />
            <woot-button type="button" variant="smooth" @click="find">
              {{ t('FIND') }}
            </woot-button>
          </div>
        </label>
        <p v-if="found" class="m-0 mt-2 text-sm text-green-700">
          {{ found.display_name }} ·
          {{
            t('FOUND', { name: found.contact_name || found.organization_name })
          }}
          ·
          {{ t('ORDERS', { n: found.orders_count }) }}
        </p>
        <div v-if="found && !found.contact_id" class="flex flex-col gap-1 mt-2">
          <span class="text-sm">
            {{ t('WHO_BRINGS', { org: found.organization_name }) }}
          </span>
          <ContactPicker
            v-model="contact"
            :organization-id="found.organization_id"
          />
        </div>
        <p v-if="searched && !found" class="m-0 mt-2 text-sm text-amber-700">
          {{ t('NOT_FOUND') }}
        </p>
        <label
          v-if="needsType"
          class="flex flex-col gap-1 mt-2 text-sm"
          data-test="pick-type"
        >
          {{ t('NEEDS_TYPE') }}
          <select v-model="asset.equipment_type_id" class="!mb-0">
            <option :value="null">{{ t('TYPE') }}</option>
            <option v-for="eq in types" :key="eq.id" :value="eq.id">
              {{ eq.name }}
            </option>
          </select>
        </label>
      </section>

      <!-- 2. Cliente y equipo nuevos -->
      <section
        v-if="searched && !found"
        class="flex flex-col gap-2 p-4 bg-white rounded-lg shadow-sm dark:bg-slate-800"
      >
        <h2 class="m-0 text-sm font-semibold">{{ t('CUSTOMER') }}</h2>
        <ContactPicker v-if="!newContact" v-model="contact" />
        <div v-else class="grid grid-cols-1 gap-2 sm:grid-cols-2">
          <input
            v-model="contactForm.name"
            type="text"
            class="!mb-0"
            :placeholder="t('CONTACT_NAME')"
          />
          <input
            v-model="contactForm.phone_number"
            type="tel"
            class="!mb-0"
            :placeholder="t('CONTACT_PHONE')"
          />
        </div>
        <label class="flex items-center gap-2 text-sm">
          <input v-model="newContact" type="checkbox" class="!m-0" />
          {{ t('NEW_CONTACT') }}
        </label>

        <h2 class="m-0 mt-2 text-sm font-semibold">{{ t('EQUIPMENT') }}</h2>
        <div class="grid grid-cols-1 gap-2 sm:grid-cols-3">
          <select v-model="asset.equipment_type_id" class="!mb-0">
            <option :value="null">{{ t('TYPE') }}</option>
            <option v-for="eq in types" :key="eq.id" :value="eq.id">
              {{ eq.name }}
            </option>
          </select>
          <input
            v-model="asset.brand"
            type="text"
            class="!mb-0"
            :placeholder="t('BRAND')"
          />
          <input
            v-model="asset.model"
            type="text"
            class="!mb-0"
            :placeholder="t('MODEL')"
          />
        </div>
        <div
          v-if="type && type.fields.length"
          class="grid grid-cols-1 gap-2 sm:grid-cols-3"
        >
          <label v-for="field in type.fields" :key="field.key" class="text-xs">
            {{ field.label }}
            <select
              v-if="field.type === 'list'"
              v-model="asset.fields[field.key]"
              class="!mb-0"
            >
              <option v-for="o in field.options" :key="o" :value="o">
                {{ o }}
              </option>
            </select>
            <input
              v-else
              v-model="asset.fields[field.key]"
              :type="
                field.type === 'number'
                  ? 'number'
                  : field.type === 'date'
                  ? 'date'
                  : 'text'
              "
              class="!mb-0"
            />
          </label>
        </div>
      </section>

      <!-- 3. Recepción -->
      <section
        v-if="searched"
        class="flex flex-col gap-3 p-4 bg-white rounded-lg shadow-sm dark:bg-slate-800"
      >
        <label v-if="type && type.meter_unit" class="text-sm font-semibold">
          {{ t('METER', { unit: type.meter_unit }) }}
          <input
            v-model="meter"
            type="number"
            min="0"
            step="0.1"
            class="!mb-0"
          />
        </label>

        <div v-if="sheet.length">
          <h2 class="m-0 mb-1 text-sm font-semibold">{{ t('SHEET') }}</h2>
          <div
            v-for="item in sheet"
            :key="item.key"
            class="flex flex-wrap items-center gap-2 py-1 border-t border-slate-100 dark:border-slate-700"
          >
            <span class="flex-1 text-sm">
              {{ item.label
              }}<span v-if="item.required" class="text-red-600">*</span>
            </span>
            <div v-if="item.kind === 'level'" class="flex flex-wrap gap-1">
              <button
                v-for="lvl in levels"
                :key="lvl"
                type="button"
                class="px-2 py-1 text-xs border rounded"
                :class="
                  answers[item.key] === lvl
                    ? 'bg-woot-500 text-white border-woot-500'
                    : 'border-slate-200'
                "
                @click="$set(answers, item.key, lvl)"
              >
                {{ lvl }}
              </button>
            </div>
            <div v-else-if="item.kind === 'yes_no'" class="flex gap-1">
              <button
                v-for="opt in [t('YES'), t('NO')]"
                :key="opt"
                type="button"
                class="px-3 py-1 text-xs border rounded"
                :class="
                  answers[item.key] === opt
                    ? 'bg-woot-500 text-white border-woot-500'
                    : 'border-slate-200'
                "
                @click="$set(answers, item.key, opt)"
              >
                {{ opt }}
              </button>
            </div>
            <input
              v-else
              v-model="answers[item.key]"
              type="text"
              class="!mb-0 w-full sm:w-64"
            />
          </div>
        </div>

        <label class="text-sm font-semibold">
          {{ t('FAULT') }}
          <textarea v-model="fault" rows="3" class="!mb-0" />
        </label>
        <div class="grid grid-cols-1 gap-2 sm:grid-cols-2">
          <label class="text-sm">
            {{ t('PROMISED') }}
            <input v-model="promised" type="datetime-local" class="!mb-0" />
          </label>
          <label class="text-sm">
            {{
              t('TECHNICIAN', {
                label: type ? type.technician_label.toLowerCase() : '',
              })
            }}
            <select v-model="assigneeId" class="!mb-0">
              <option value="">—</option>
              <option v-for="agent in agents" :key="agent.id" :value="agent.id">
                {{ agent.name }}
              </option>
            </select>
          </label>
        </div>
        <label class="text-sm">
          {{ t('PHOTOS') }}
          <input
            type="file"
            accept="image/*"
            capture="environment"
            multiple
            class="!mb-0"
            @change="onPhotos"
          />
        </label>
        <div>
          <p class="m-0 mb-1 text-sm">{{ t('SIGNATURE') }}</p>
          <SignaturePad v-model="signature" />
          <div class="flex items-center gap-2 mt-1">
            <input
              v-model="signedBy"
              type="text"
              class="!mb-0 flex-1"
              :placeholder="t('SIGNED_BY')"
            />
          </div>
        </div>
        <woot-submit-button
          :button-text="t('SUBMIT')"
          :loading="saving"
          :disabled="!canSubmit"
        />
      </section>
    </form>
  </div>
</template>
