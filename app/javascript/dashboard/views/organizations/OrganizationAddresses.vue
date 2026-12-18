<!--
  Migración CRM Zeus F3 — ficha de la organización › Domicilios: el domicilio principal y los consignatarios (las
  demás direcciones, como en CRM Zeus). Uno solo es «para facturar»; el domicilio no se borra, solo se edita.
-->
<script>
import { useAlert } from 'dashboard/composables';
import OrganizationsAPI from 'dashboard/api/organizations';
import CrmCatalogs from 'dashboard/api/crmCatalogs';
import AddressFields from 'dashboard/views/crmZeus/AddressFields.vue';
import { blankAddress } from 'dashboard/views/crmZeus/crmHelpers';

const FIELDS = [
  'consignee_name',
  'street',
  'exterior_number',
  'interior_number',
  'neighborhood',
  'town',
  'reference',
  'city_id',
  'postal_code',
  'tax_id',
  'phone',
  'phone2',
  'email',
  'contact_name',
  'is_primary',
  'for_billing',
];

export default {
  name: 'OrganizationAddresses',
  components: { AddressFields },
  props: {
    organizationId: { type: Number, required: true },
    canEdit: { type: Boolean, default: false },
  },
  emits: ['crmzeusSynced'], // CrmZeus E4: la ficha muestra la liga y el error
  data() {
    return {
      addresses: [],
      countries: [],
      loading: false,
      editing: null, // la dirección en edición (nueva o existente)
      saving: false,
    };
  },
  computed: {
    hasHome() {
      return this.addresses.some(a => a.is_primary);
    },
  },
  mounted() {
    this.fetch();
    CrmCatalogs.fetch()
      .then(({ data }) => {
        this.countries = data.countries || [];
      })
      .catch(() => {});
  },
  methods: {
    async fetch() {
      this.loading = true;
      try {
        const { data } = await OrganizationsAPI.addresses(this.organizationId);
        this.addresses = data.addresses || [];
      } catch {
        this.addresses = [];
      } finally {
        this.loading = false;
      }
    },
    add() {
      this.editing = { ...blankAddress(), is_primary: !this.hasHome };
    },
    edit(address) {
      this.editing = { ...blankAddress(), ...address };
    },
    async save() {
      this.saving = true;
      try {
        const address = Object.fromEntries(
          FIELDS.filter(field => this.editing[field] !== undefined).map(
            field => [
              field,
              this.editing[field] === '' ? null : this.editing[field],
            ]
          )
        );
        if (this.editing.id) address.id = this.editing.id;
        await OrganizationsAPI.saveAddress(this.organizationId, address);
        if (this.editing.is_primary) await this.syncCrmzeus();
        this.editing = null;
        this.fetch();
      } catch (error) {
        useAlert(
          error?.response?.data?.error || this.$t('ORGANIZATIONS.ERROR')
        );
      } finally {
        this.saving = false;
      }
    },
    // CrmZeus E3: el domicilio principal es el de Kontrolya CRM Administrativo; el servidor ignora a los prospectos.
    async syncCrmzeus() {
      try {
        const { data } = await OrganizationsAPI.syncCrmzeus(
          this.organizationId
        );
        this.$emit('crmzeusSynced', { key: data.key, crmzeus: data.crmzeus });
        if (data.crmzeus_notes?.length)
          useAlert(
            this.$t('ORGANIZATIONS.CRMZEUS_NOTES', {
              notes: data.crmzeus_notes.join('; '),
            })
          );
      } catch (error) {
        const data = error?.response?.data || {};
        if (data.crmzeus)
          this.$emit('crmzeusSynced', {
            key: data.key,
            crmzeus: data.crmzeus,
          });
        useAlert(data.error || this.$t('ORGANIZATIONS.ERROR'));
      }
    },
    async remove(address) {
      try {
        await OrganizationsAPI.removeAddress(this.organizationId, address.id);
        this.fetch();
      } catch (error) {
        useAlert(
          error?.response?.data?.error || this.$t('ORGANIZATIONS.ERROR')
        );
      }
    },
  },
};
</script>

<template>
  <section class="flex flex-col gap-3">
    <div class="flex items-center justify-between gap-2">
      <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
        {{ $t('ORGANIZATIONS.ADDRESSES.HINT') }}
      </p>
      <woot-button
        v-if="canEdit"
        size="small"
        variant="smooth"
        icon="add"
        data-test="organization-address-add"
        @click="add"
      >
        {{
          hasHome
            ? $t('ORGANIZATIONS.ADDRESSES.ADD_CONSIGNEE')
            : $t('ORGANIZATIONS.ADDRESSES.ADD_HOME')
        }}
      </woot-button>
    </div>

    <p v-if="loading" class="m-0 text-sm text-slate-400">
      {{ $t('ORGANIZATIONS.ADDRESSES.LOADING') }}
    </p>
    <p v-else-if="!addresses.length" class="m-0 text-sm text-slate-500">
      {{ $t('ORGANIZATIONS.ADDRESSES.EMPTY') }}
    </p>
    <ul v-else class="flex flex-col gap-2 p-0 m-0 list-none">
      <li
        v-for="address in addresses"
        :key="address.id"
        class="flex flex-wrap items-start justify-between gap-2 p-3 bg-white border rounded-lg dark:bg-slate-800 border-slate-100 dark:border-slate-700"
        :data-test="`organization-address-${address.id}`"
      >
        <div class="flex-1 min-w-0">
          <p
            class="flex flex-wrap items-center gap-2 m-0 text-sm font-medium text-slate-800 dark:text-slate-100"
          >
            {{ address.consignee_name }}
            <span
              v-if="address.is_primary"
              class="px-2 py-0.5 text-xs rounded-full bg-woot-50 text-woot-700 dark:bg-woot-800 dark:text-woot-100"
            >
              {{ $t('ORGANIZATIONS.ADDRESSES.HOME') }}
            </span>
            <span
              v-if="address.for_billing"
              class="px-2 py-0.5 text-xs rounded-full bg-green-50 text-green-700 dark:bg-green-900/30 dark:text-green-300"
            >
              {{ $t('ORGANIZATIONS.ADDRESSES.BILLING') }}
            </span>
          </p>
          <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
            {{ address.full_address || '—' }}
          </p>
          <p
            v-if="address.contact_name || address.phone"
            class="m-0 text-xs text-slate-500"
          >
            {{
              [address.contact_name, address.phone].filter(Boolean).join(' · ')
            }}
          </p>
        </div>
        <div v-if="canEdit" class="flex gap-1">
          <woot-button
            size="tiny"
            variant="clear"
            color-scheme="secondary"
            icon="edit"
            @click="edit(address)"
          />
          <woot-button
            v-if="!address.is_primary"
            size="tiny"
            variant="clear"
            color-scheme="alert"
            icon="delete"
            @click="remove(address)"
          />
        </div>
      </li>
    </ul>

    <woot-modal
      v-if="editing"
      :show="!!editing"
      :on-close="() => (editing = null)"
      size="medium"
    >
      <form class="flex flex-col gap-2 p-6" @submit.prevent="save">
        <h3
          class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
        >
          {{
            editing.is_primary
              ? $t('ORGANIZATIONS.ADDRESSES.HOME')
              : $t('ORGANIZATIONS.ADDRESSES.CONSIGNEE')
          }}
        </h3>
        <AddressFields
          v-model="editing"
          :countries="countries"
          :consignee="!editing.is_primary"
        />
        <label class="flex items-center gap-2">
          <input v-model="editing.for_billing" type="checkbox" class="!m-0" />
          {{ $t('ORGANIZATIONS.ADDRESSES.FOR_BILLING') }}
        </label>
        <div class="flex justify-end gap-2 mt-2">
          <button type="button" class="button clear" @click="editing = null">
            {{ $t('ORGANIZATIONS.FORM.CANCEL') }}
          </button>
          <woot-submit-button
            :loading="saving"
            :button-text="$t('ORGANIZATIONS.FORM.SAVE')"
          />
        </div>
      </form>
    </woot-modal>
  </section>
</template>
