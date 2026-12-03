<!--
  Control de viáticos › «Registrar gasto»: a nombre de (el vendedor solo a su nombre; el capturista también choferes),
  fecha, tipo, monto, factura o ticket, foto o PDF del ticket y, si aplica, el camión y una nota.
-->
<script>
import { useAlert } from 'dashboard/composables';
import TravelExpensesAPI from 'dashboard/api/travelExpenses';
import { localDateISO } from 'dashboard/helper/localDate';

const T = 'TRAVEL_EXPENSES';
export const CATEGORIES = [
  'fuel',
  'tolls',
  'food',
  'lodging',
  'parking',
  'parts',
  'other',
];

const today = () => localDateISO();

export default {
  name: 'ExpenseForm',
  props: {
    people: { type: Object, required: true }, // { users: [], drivers: [] }
  },
  emits: ['saved', 'close'],
  data() {
    return {
      person: '',
      spentOn: today(),
      category: 'fuel',
      amount: '',
      invoice: false,
      note: '',
      assetId: '',
      file: null,
      saving: false,
      categories: CATEGORIES,
    };
  },
  computed: {
    options() {
      const users = (this.people.users || []).map(u => ({
        value: `u:${u.user_id}`,
        label: u.name,
      }));
      const drivers = (this.people.drivers || []).map(d => ({
        value: `c:${d.contact_id}`,
        label: `${d.name} · ${this.t('DRIVER')}`,
      }));
      return [...users, ...drivers];
    },
  },
  watch: {
    // Al elegir un chofer se pone su camión habitual (Flotilla); se puede cambiar.
    person(value) {
      const [kind, id] = value.split(':');
      if (kind !== 'c') return;
      const truck = (this.people.vehicles || []).find(
        v => String(v.default_driver_id) === id
      );
      if (truck) this.assetId = truck.id;
    },
  },
  mounted() {
    if (this.options.length === 1) this.person = this.options[0].value;
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    onFile(event) {
      [this.file] = event.target.files;
    },
    async save() {
      if (!this.person || !Number(this.amount)) {
        useAlert(this.t('FORM.MISSING'));
        return;
      }
      const form = new FormData();
      const [kind, id] = this.person.split(':');
      form.append(kind === 'u' ? 'user_id' : 'contact_id', id);
      form.append('spent_on', this.spentOn);
      form.append('category', this.category);
      form.append('amount', this.amount);
      form.append('invoice', this.invoice ? 'true' : 'false');
      if (this.note) form.append('note', this.note);
      if (this.assetId) form.append('customer_asset_id', this.assetId);
      if (this.file) form.append('receipt', this.file);
      this.saving = true;
      try {
        await TravelExpensesAPI.create(form);
        useAlert(this.t('FORM.SAVED'));
        this.$emit('saved');
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('ERROR'));
      } finally {
        this.saving = false;
      }
    },
  },
};
</script>

<template>
  <form
    class="grid gap-3 p-4 bg-white border rounded-lg sm:grid-cols-3 dark:bg-slate-800 border-slate-100 dark:border-slate-700"
    data-test="expense-form"
    @submit.prevent="save"
  >
    <label class="text-sm">
      {{ t('FORM.PERSON') }}
      <select v-model="person" class="!mb-0">
        <option value="" disabled>{{ t('FORM.PICK') }}</option>
        <option v-for="o in options" :key="o.value" :value="o.value">
          {{ o.label }}
        </option>
      </select>
    </label>
    <label class="text-sm">
      {{ t('FORM.DATE') }}
      <input v-model="spentOn" type="date" class="!mb-0" />
    </label>
    <label class="text-sm">
      {{ t('FORM.CATEGORY') }}
      <select v-model="category" class="!mb-0">
        <option v-for="c in categories" :key="c" :value="c">
          {{ t(`CATEGORIES.${c}`) }}
        </option>
      </select>
    </label>
    <label class="text-sm">
      {{ t('FORM.AMOUNT') }}
      <input v-model="amount" type="number" min="0" step="0.01" class="!mb-0" />
    </label>
    <label class="text-sm">
      {{ t('FORM.RECEIPT') }}
      <input
        type="file"
        accept="image/*,application/pdf"
        class="!mb-0"
        @change="onFile"
      />
    </label>
    <label v-if="(people.vehicles || []).length" class="text-sm">
      {{ t('FORM.VEHICLE') }}
      <select v-model="assetId" class="!mb-0">
        <option value="">{{ t('FORM.NO_VEHICLE') }}</option>
        <option v-for="v in people.vehicles" :key="v.id" :value="v.id">
          {{ v.name }}
        </option>
      </select>
    </label>
    <label class="flex items-center gap-2 text-sm sm:mt-6">
      <input v-model="invoice" type="checkbox" />
      {{ t('FORM.INVOICE') }}
    </label>
    <label class="text-sm sm:col-span-3">
      {{ t('FORM.NOTE') }}
      <input
        v-model="note"
        type="text"
        class="!mb-0"
        :placeholder="t('FORM.NOTE_PLACEHOLDER')"
      />
    </label>
    <div class="flex justify-end gap-2 sm:col-span-3">
      <woot-button
        type="button"
        variant="clear"
        color-scheme="secondary"
        @click="$emit('close')"
      >
        {{ t('CANCEL') }}
      </woot-button>
      <woot-button type="submit" :is-loading="saving">
        {{ t('FORM.SAVE') }}
      </woot-button>
    </div>
  </form>
</template>
