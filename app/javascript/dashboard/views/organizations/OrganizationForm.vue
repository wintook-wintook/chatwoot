<!--
  Plan-Organizaciones O1 + Migración CRM Zeus F3 — alta y edición de una organización (panel lateral), con las
  pestañas del formulario de CRM Zeus: General · Domicilio · Administración · Notas.
  Empresa (se le factura: RFC y datos fiscales) o Público en general (sin factura) es aparte de la etapa. Desde un
  contacto («Convertir en prospecto») se llena con su empresa escrita o, sin ella, con su nombre como público en
  general, y el contacto queda ligado. Las listas (tipo de cliente, calificación, giro, origen, zona, cobrador),
  monedas y ubicaciones son los catálogos de CRM Zeus; el vendedor es el responsable. Los consignatarios (otras
  direcciones) se manejan en la ficha, pestaña «Domicilios».
-->
<script>
import { getUserAccess, isDistributor } from 'dashboard/helper/accessHelper';
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import OrganizationsAPI from 'dashboard/api/organizations';
import PaymentTermsAPI from 'dashboard/api/paymentTerms';
import CrmCatalogs from 'dashboard/api/crmCatalogs';
import AddressFields from 'dashboard/views/crmZeus/AddressFields.vue';
import {
  ADDRESS_FIELDS,
  LOOKUP_KINDS,
  blankAddress,
  defaultId,
} from 'dashboard/views/crmZeus/crmHelpers';
import { KINDS } from './organizationHelpers';

const TABS = ['general', 'address', 'admin', 'notes'];
// Lo que se manda tal cual (vacío → null).
const PLAIN = [
  'name',
  'kind',
  'phone_number',
  'owner_id',
  'notes',
  'key',
  'email',
  'respect_seller',
  'currency_id',
  'credit_limit',
  'status',
  'charge_taxes',
  'withholds_taxes',
  ...LOOKUP_KINDS.map(kind => `${kind}_id`),
];
// Solo de una empresa (público en general no factura).
const COMPANY_ONLY = [
  'legal_name',
  'tax_id',
  'website',
  'email_domain',
  'cfdi_use',
  'sat_payment_form',
  'invoice_email',
];

export default {
  name: 'OrganizationForm',
  components: { AddressFields },
  props: {
    show: { type: Boolean, default: false },
    organization: { type: Object, default: null },
    // «Convertir en prospecto» desde la página del contacto.
    contact: { type: Object, default: null },
  },
  emits: ['close', 'saved'],
  data() {
    return {
      tabs: TABS,
      tab: 'general',
      form: this.blank(),
      home: blankAddress(),
      stage: 'prospect',
      saving: false,
      paymentTerms: null, // Catálogos › Condiciones de pago (null: sin acceso o sin cargar → no se manda)
      catalogs: { lookups: {}, currencies: [], countries: [], statuses: [] },
    };
  },
  computed: {
    // Rol «Distribuidor» (2026-12-03): sin convertir a cliente, importar/exportar ni condiciones de crédito
    // (el servidor también lo cumple: Distributors).
    distributor() {
      return isDistributor(
        getUserAccess(
          this.$store.getters.getCurrentUser,
          this.$store.getters.getCurrentAccountId
        )
      );
    },
    ...mapGetters({
      agents: 'agents/getAgents',
      accountId: 'getCurrentAccountId',
    }),
    // Plan-Organizador-Sectores F1.3 — tarifa por hora del cliente (Horas por cobrar).
    billableHours() {
      return this.$store.getters['accounts/hasCapability'](
        this.accountId,
        'billable_hours'
      );
    },
    isEdit() {
      return !!(this.organization && this.organization.id);
    },
    isCompany() {
      return this.form.kind === 'company';
    },
    kinds() {
      return KINDS;
    },
    lookupKinds() {
      return LOOKUP_KINDS.filter(kind => kind !== 'collector');
    },
    isSuspended() {
      return this.form.status && this.form.status !== 'active';
    },
    suspensionLabels() {
      const kind = this.form.status === 'inactive' ? 'INACTIVE' : 'SUSPENDED';
      return {
        date: this.$t(`CRM_ZEUS.SUSPENSION.${kind}_ON`),
        reason: this.$t(`CRM_ZEUS.SUSPENSION.${kind}_REASON`),
      };
    },
    canSave() {
      return !!(this.form.name || '').trim();
    },
    // Las activas y la que ya tiene aunque esté desactivada.
    paymentTermOptions() {
      return (this.paymentTerms || []).filter(
        term => term.active || term.id === Number(this.form.payment_term_id)
      );
    },
    hasHomeAddress() {
      return ADDRESS_FIELDS.concat(['city_id']).some(field => this.home[field]);
    },
    // CrmZeus (2026-12-17): ligado a Kontrolya CRM Administrativo, el domicilio exige calle y ciudad (el servidor también
    // lo valida). Se revisa antes de guardar la organización para no dejarla guardada a medias.
    // Solo el cliente ligado: el prospecto no exige calle ni ciudad en CRMZeus (2026-12-19).
    crmzeusAddressError() {
      if (!this.organization?.crmzeus?.crmzeus_id) return '';
      if (this.organization.stage !== 'customer') return '';
      if (!this.hasHomeAddress && !this.home.id) return '';
      if (!(this.home.street || '').trim())
        return this.$t('ORGANIZATIONS.CRMZEUS.STREET_REQUIRED');
      if (!this.home.city_id)
        return this.$t('ORGANIZATIONS.CRMZEUS.CITY_REQUIRED');
      return '';
    },
  },
  watch: {
    show: {
      immediate: true,
      handler(open) {
        if (!open) return;
        this.tab = 'general';
        this.stage = 'prospect'; // toda organización nueva nace como prospecto (no se pregunta)
        this.home = blankAddress();
        this.form = this.isEdit
          ? this.fromOrganization(this.organization)
          : this.withDefaults(this.fromContact());
        if (this.isEdit) this.loadAddresses();
      },
    },
  },
  mounted() {
    this.$store.dispatch('agents/get');
    this.fetchPaymentTerms();
    this.fetchCatalogs();
  },
  methods: {
    blank() {
      return {
        name: '',
        kind: 'company',
        tax_id: '',
        website: '',
        email_domain: '',
        phone_number: '',
        owner_id: null,
        notes: '',
        hourly_rate: '',
        payment_term_id: '',
        key: '',
        legal_name: '',
        email: '',
        invoice_email: '',
        cfdi_use: '',
        sat_payment_form: '',
        respect_seller: false,
        currency_id: '',
        credit_limit: 0,
        status: 'active',
        suspended_on: '',
        suspension_reason: '',
        charge_taxes: true,
        withholds_taxes: false,
        ...Object.fromEntries(LOOKUP_KINDS.map(kind => [`${kind}_id`, ''])),
      };
    },
    fromOrganization(organization) {
      const form = { ...this.blank() };
      Object.keys(form).forEach(field => {
        const value = organization[field];
        if (value !== null && value !== undefined) form[field] = value;
      });
      return form;
    },
    // Al dar de alta se proponen los predeterminados de cada catálogo (como CRM Zeus).
    withDefaults(form) {
      const result = { ...form };
      LOOKUP_KINDS.forEach(kind => {
        result[`${kind}_id`] =
          defaultId(this.catalogs.lookups[kind] || []) || '';
      });
      result.currency_id = defaultId(this.catalogs.currencies) || '';
      return result;
    },
    async fetchPaymentTerms() {
      try {
        const { data } = await PaymentTermsAPI.list();
        this.paymentTerms = data.payment_terms || [];
      } catch {
        this.paymentTerms = null;
      }
    },
    async fetchCatalogs() {
      try {
        const { data } = await CrmCatalogs.fetch();
        this.catalogs = data;
        if (this.show && !this.isEdit) this.form = this.withDefaults(this.form);
      } catch {
        // Sin acceso a los catálogos: el formulario sigue sin listas.
      }
    },
    async loadAddresses() {
      try {
        const { data } = await OrganizationsAPI.addresses(this.organization.id);
        const home = (data.addresses || []).find(a => a.is_primary);
        if (home) this.home = { ...blankAddress(), ...home };
      } catch {
        // Sin domicilio que mostrar.
      }
    },
    // Desde el contacto: Público en general con su nombre y teléfono; si es una empresa se cambia el tipo
    // y el nombre (el campo «Empresa» del contacto ya no se usa).
    fromContact() {
      const form = this.blank();
      if (!this.contact) return form;
      return {
        ...form,
        name: this.contact.name || '',
        kind: 'general_public',
        phone_number: this.contact.phone_number || '',
      };
    },
    payload() {
      const form = this.form;
      const data = {};
      const value = field => (form[field] === '' ? null : form[field]);
      PLAIN.forEach(field => {
        data[field] = value(field);
      });
      data.name = form.name.trim();
      data.credit_limit = Number(form.credit_limit) || 0;
      data.suspended_on = this.isSuspended ? value('suspended_on') : null;
      data.suspension_reason = this.isSuspended
        ? value('suspension_reason')
        : null;
      if (this.paymentTerms) data.payment_term_id = value('payment_term_id');
      if (this.billableHours) data.hourly_rate = value('hourly_rate');
      // Público en general no factura: sin RFC ni datos de empresa.
      COMPANY_ONLY.forEach(field => {
        data[field] = this.isCompany ? value(field) : null;
      });
      return data;
    },
    addressPayload() {
      const fields = [
        ...ADDRESS_FIELDS,
        'id',
        'consignee_name',
        'city_id',
        'tax_id',
        'phone',
        'phone2',
        'email',
        'contact_name',
        'for_billing',
      ];
      const address = Object.fromEntries(
        fields
          .filter(field => this.home[field] !== undefined)
          .map(field => [
            field,
            this.home[field] === '' ? null : this.home[field],
          ])
      );
      return { ...address, is_primary: true };
    },
    // CrmZeus E3: el cliente o el prospecto (2026-12-19) se manda a Kontrolya CRM Administrativo ya con su domicilio
    // guardado. Si CRMZeus no lo acepta, lo de Wintook ya quedó: se avisa con su mensaje. Regresa el texto de la alerta.
    async syncCrmzeus(organization) {
      try {
        const { data } = await OrganizationsAPI.syncCrmzeus(organization.id);
        Object.assign(organization, { key: data.key, crmzeus: data.crmzeus });
        return data.crmzeus_notes?.length
          ? this.$t('ORGANIZATIONS.CRMZEUS_NOTES', {
              notes: data.crmzeus_notes.join('; '),
            })
          : this.$t('ORGANIZATIONS.SAVED');
      } catch (error) {
        const data = error?.response?.data || {};
        if (data.crmzeus)
          Object.assign(organization, { key: data.key, crmzeus: data.crmzeus });
        return data.error || this.$t('ORGANIZATIONS.ERROR');
      }
    },
    async save() {
      if (!this.canSave) return;
      if (this.crmzeusAddressError) {
        this.tab = 'address';
        useAlert(this.crmzeusAddressError);
        return;
      }
      this.saving = true;
      try {
        const { data } = this.isEdit
          ? await OrganizationsAPI.update(this.organization.id, this.payload())
          : await OrganizationsAPI.create(this.payload(), {
              contactId: this.contact && this.contact.id,
              stage: this.stage,
            });
        if (this.hasHomeAddress || this.home.id) {
          await OrganizationsAPI.saveAddress(
            data.organization.id,
            this.addressPayload()
          );
        }
        const message = await this.syncCrmzeus(data.organization);
        useAlert(message);
        this.$emit('saved', data.organization);
      } catch (error) {
        useAlert(
          error?.response?.data?.error || this.$t('ORGANIZATIONS.ERROR')
        );
      } finally {
        this.saving = false;
      }
    },
  },
};
</script>

<template>
  <woot-modal
    :show="show"
    :on-close="() => $emit('close')"
    modal-type="right-aligned"
    size="wide"
  >
    <div class="flex flex-col h-auto">
      <woot-modal-header
        :header-title="
          isEdit
            ? $t('ORGANIZATIONS.FORM.EDIT_TITLE')
            : contact
            ? $t('ORGANIZATIONS.FORM.FROM_CONTACT_TITLE', {
                name: contact.name,
              })
            : $t('ORGANIZATIONS.FORM.NEW_TITLE')
        "
      />
      <nav class="flex flex-wrap gap-1 px-8 pt-2">
        <button
          v-for="t in tabs"
          :key="t"
          type="button"
          class="px-3 py-1.5 text-sm border-b-2"
          :class="
            tab === t
              ? 'border-woot-500 text-woot-600 font-medium'
              : 'border-transparent text-slate-600 dark:text-slate-300'
          "
          :data-test="`organization-form-tab-${t}`"
          @click="tab = t"
        >
          {{ $t(`ORGANIZATIONS.FORM.TABS.${t}`) }}
        </button>
      </nav>
      <form
        class="flex flex-col self-stretch w-full gap-1 px-8 pt-4 pb-0"
        @submit.prevent="save"
      >
        <!-- General -->
        <div v-show="tab === 'general'" class="flex flex-col gap-1">
          <!-- Empresa (factura) | Público en general (sin factura) -->
          <div class="mb-3">
            <span
              class="text-sm font-medium text-slate-800 dark:text-slate-100"
            >
              {{ $t('ORGANIZATIONS.FORM.KIND') }}
            </span>
            <div class="flex gap-2 mt-1">
              <button
                v-for="kind in kinds"
                :key="kind"
                type="button"
                class="flex flex-col items-start flex-1 px-3 py-2 text-left border rounded-md"
                :class="
                  form.kind === kind
                    ? 'border-woot-500 bg-woot-25 dark:bg-woot-900/30'
                    : 'border-slate-100 dark:border-slate-700'
                "
                @click="form.kind = kind"
              >
                <span
                  class="text-sm font-medium text-slate-800 dark:text-slate-100"
                >
                  {{ $t(`ORGANIZATIONS.KINDS.${kind}`) }}
                </span>
                <span class="text-xs text-slate-500 dark:text-slate-400">
                  {{ $t(`ORGANIZATIONS.KIND_HINTS.${kind}`) }}
                </span>
              </button>
            </div>
          </div>

          <div class="grid grid-cols-1 gap-x-4 sm:grid-cols-[2fr_1fr]">
            <label>
              {{
                isCompany
                  ? $t('ORGANIZATIONS.FORM.TRADE_NAME')
                  : $t('ORGANIZATIONS.FORM.PERSON_NAME')
              }}
              <input v-model="form.name" type="text" required maxlength="200" />
            </label>
            <label>
              {{ $t('CRM_ZEUS.FIELDS.KEY') }}
              <input v-model="form.key" type="text" maxlength="20" />
            </label>
          </div>
          <label v-if="isCompany">
            {{ $t('CRM_ZEUS.FIELDS.LEGAL_NAME') }}
            <input v-model="form.legal_name" type="text" maxlength="100" />
          </label>

          <div class="grid grid-cols-1 gap-x-4 sm:grid-cols-2">
            <label v-for="kind in lookupKinds" :key="kind">
              {{ $t(`CRM_ZEUS.LOOKUPS.${kind.toUpperCase()}`) }}
              <select
                v-model="form[`${kind}_id`]"
                :data-test="`organization-${kind}`"
              >
                <option value="">—</option>
                <option
                  v-for="item in catalogs.lookups[kind] || []"
                  :key="item.id"
                  :value="item.id"
                >
                  {{ item.name }}
                </option>
              </select>
            </label>
            <label v-if="!distributor">
              {{ $t('ORGANIZATIONS.FORM.SELLER') }}
              <select v-model="form.owner_id">
                <option :value="null">
                  {{ $t('ORGANIZATIONS.FORM.OWNER_NONE') }}
                </option>
                <option
                  v-for="agent in agents"
                  :key="agent.id"
                  :value="agent.id"
                >
                  {{ agent.name }}
                </option>
              </select>
            </label>
          </div>
          <label class="flex items-center gap-2">
            <input v-model="form.respect_seller" type="checkbox" class="!m-0" />
            {{ $t('CRM_ZEUS.FIELDS.RESPECT_SELLER') }}
          </label>

          <div class="grid grid-cols-1 gap-x-4 sm:grid-cols-2">
            <label>
              {{ $t('ORGANIZATIONS.FORM.PHONE') }}
              <input v-model="form.phone_number" type="text" />
            </label>
            <label>
              {{ $t('CRM_ZEUS.FIELDS.EMAIL') }}
              <input v-model="form.email" type="email" />
            </label>
            <template v-if="isCompany">
              <label>
                {{ $t('ORGANIZATIONS.FORM.WEBSITE') }}
                <input v-model="form.website" type="text" />
              </label>
              <label>
                {{ $t('ORGANIZATIONS.FORM.EMAIL_DOMAIN') }}
                <input
                  v-model="form.email_domain"
                  type="text"
                  :placeholder="
                    $t('ORGANIZATIONS.FORM.EMAIL_DOMAIN_PLACEHOLDER')
                  "
                />
              </label>
            </template>
          </div>
        </div>

        <!-- Domicilio (las demás direcciones, en la ficha › Domicilios) -->
        <div v-show="tab === 'address'">
          <p class="mt-0 mb-3 text-sm text-slate-600 dark:text-slate-300">
            {{ $t('ORGANIZATIONS.FORM.ADDRESS_HINT') }}
          </p>
          <AddressFields v-model="home" :countries="catalogs.countries" />
        </div>

        <!-- Administración -->
        <div v-show="tab === 'admin'" class="flex flex-col gap-1">
          <div class="grid grid-cols-1 gap-x-4 sm:grid-cols-2">
            <label v-if="isCompany">
              {{ $t('ORGANIZATIONS.FORM.TAX_ID') }}
              <input
                v-model="form.tax_id"
                type="text"
                maxlength="20"
                class="uppercase"
              />
            </label>
            <label v-if="!distributor && paymentTermOptions.length">
              {{ $t('ORGANIZATIONS.FORM.PAYMENT_TERM') }}
              <select v-model="form.payment_term_id">
                <option value="">
                  {{ $t('ORGANIZATIONS.FORM.PAYMENT_TERM_NONE') }}
                </option>
                <option
                  v-for="term in paymentTermOptions"
                  :key="term.id"
                  :value="term.id"
                >
                  {{ term.name }}
                </option>
              </select>
            </label>
            <label>
              {{ $t('CRM_ZEUS.LOOKUPS.COLLECTOR') }}
              <select v-model="form.collector_id">
                <option value="">—</option>
                <option
                  v-for="item in catalogs.lookups.collector || []"
                  :key="item.id"
                  :value="item.id"
                >
                  {{ item.name }}
                </option>
              </select>
            </label>
            <label v-if="!distributor">
              {{ $t('CRM_ZEUS.FIELDS.CREDIT_LIMIT') }}
              <input
                v-model.number="form.credit_limit"
                type="number"
                min="0"
                step="0.01"
                class="text-right"
              />
            </label>
            <label v-if="!distributor">
              {{ $t('CRM_ZEUS.FIELDS.CURRENCY') }}
              <select v-model="form.currency_id">
                <option value="">—</option>
                <option
                  v-for="currency in catalogs.currencies"
                  :key="currency.id"
                  :value="currency.id"
                >
                  {{ currency.name }}
                </option>
              </select>
            </label>
            <label>
              {{ $t('CRM_ZEUS.FIELDS.STATUS') }}
              <select v-model="form.status" data-test="organization-status">
                <option
                  v-for="status in catalogs.statuses.length
                    ? catalogs.statuses
                    : ['active']"
                  :key="status"
                  :value="status"
                >
                  {{ $t(`CRM_ZEUS.STATUS.${status.toUpperCase()}`) }}
                </option>
              </select>
            </label>
          </div>
          <div
            v-if="isSuspended"
            class="grid grid-cols-1 gap-x-4 sm:grid-cols-[1fr_3fr]"
          >
            <label>
              {{ suspensionLabels.date }}
              <input v-model="form.suspended_on" type="date" />
            </label>
            <label>
              {{ suspensionLabels.reason }}
              <input
                v-model="form.suspension_reason"
                type="text"
                maxlength="250"
              />
            </label>
          </div>
          <template v-if="isCompany">
            <div class="flex flex-wrap gap-6">
              <label class="flex items-center gap-2">
                <input
                  v-model="form.charge_taxes"
                  type="checkbox"
                  class="!m-0"
                />
                {{ $t('CRM_ZEUS.FIELDS.CHARGE_TAXES') }}
              </label>
              <label class="flex items-center gap-2">
                <input
                  v-model="form.withholds_taxes"
                  type="checkbox"
                  class="!m-0"
                />
                {{ $t('CRM_ZEUS.FIELDS.WITHHOLDS_TAXES') }}
              </label>
            </div>
            <div class="grid grid-cols-1 gap-x-4 mt-2 sm:grid-cols-3">
              <label>
                {{ $t('CRM_ZEUS.FIELDS.CFDI_USE') }}
                <input
                  v-model="form.cfdi_use"
                  type="text"
                  maxlength="4"
                  :placeholder="$t('CRM_ZEUS.FIELDS.CFDI_USE_PLACEHOLDER')"
                />
              </label>
              <label>
                {{ $t('CRM_ZEUS.FIELDS.SAT_PAYMENT_FORM') }}
                <input
                  v-model="form.sat_payment_form"
                  type="text"
                  maxlength="3"
                  :placeholder="
                    $t('CRM_ZEUS.FIELDS.SAT_PAYMENT_FORM_PLACEHOLDER')
                  "
                />
              </label>
              <label>
                {{ $t('CRM_ZEUS.FIELDS.INVOICE_EMAIL') }}
                <input v-model="form.invoice_email" type="email" />
              </label>
            </div>
          </template>
          <label v-if="billableHours && !distributor">
            {{ $t('ORGANIZATIONS.FORM.HOURLY_RATE') }}
            <input
              v-model="form.hourly_rate"
              type="number"
              min="0"
              step="0.01"
              data-test="organization-hourly-rate"
            />
            <span class="text-xs text-slate-500 dark:text-slate-400">{{
              $t('ORGANIZATIONS.FORM.HOURLY_RATE_HINT')
            }}</span>
          </label>
        </div>

        <!-- Notas -->
        <div v-show="tab === 'notes'">
          <label>
            {{ $t('ORGANIZATIONS.FORM.NOTES') }}
            <textarea v-model="form.notes" rows="8" />
          </label>
        </div>

        <div
          class="sticky bottom-0 z-10 flex justify-end gap-2 px-8 py-3 mt-4 -mx-8 bg-white border-t dark:bg-slate-800 border-slate-50 dark:border-slate-700"
        >
          <button type="button" class="button clear" @click="$emit('close')">
            {{ $t('ORGANIZATIONS.FORM.CANCEL') }}
          </button>
          <woot-submit-button
            :loading="saving"
            :disabled="!canSave"
            :button-text="$t('ORGANIZATIONS.FORM.SAVE')"
          />
        </div>
      </form>
    </div>
  </woot-modal>
</template>
