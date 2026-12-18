<!--
  Plan-Organizaciones O1 — página de la organización: sus datos, los contactos ligados
  (agregar / quitar), el cambio de etapa (Marcar como cliente / Regresar a prospecto: solo
  cambia la etapa, lo demás queda igual) y la bitácora de quién lo cambió.
  Reacomodo 2026-12-01 (como la página del contacto): a la izquierda los datos (el portal es un botón arriba, 2026-12-09); a la derecha 5 pestañas
  por área (como el menú), cada una con sus sub-pestañas (en la dirección: ?tab=grupo&sub=parte):
    Contactos (N) · Pendientes (N) · Ventas (Oportunidades, Cotizaciones, Contratos) · Servicio (Casos, Equipos) ·
    Obligaciones (Obligaciones y documentos, Pagos del cliente, Vencimientos; solo con su capacidad) · Bitácora.
  ?tab= con una parte (p. ej. ?tab=deadlines) también abre su grupo.
  «Pendientes» (2026-12-11, antes Servicio › Tareas; conserva la clave `tasks`): las tareas de la organización y de
  sus contactos. Al entrar, en Contactos, la línea de qué onda con ellas; lo concluido va en la Bitácora.
-->
<script>
import { getUserAccess, isDistributor } from 'dashboard/helper/accessHelper';
import InternalUseTag from './InternalUseTag.vue';
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import OrganizationsAPI from 'dashboard/api/organizations';
import ContactAPI from 'dashboard/api/contacts';
import Spinner from 'shared/components/Spinner.vue';
import ContactPicker from 'dashboard/views/gestorTickets/ContactPicker.vue';
import OrganizationForm from './OrganizationForm.vue';
import OrganizationActivity from './OrganizationActivity.vue';
import CaseTicketInternalModal from 'dashboard/views/gestorTickets/CaseTicketInternalModal.vue'; // casos de la organización
import ContactContractsTab from 'dashboard/routes/dashboard/contacts/components/ContactContractsTab.vue'; // contratos, también sin contacto
import ContactAssetsTab from 'dashboard/routes/dashboard/contacts/components/ContactAssetsTab.vue'; // equipos, también sin contacto
import ContactTasksTab from 'dashboard/routes/dashboard/contacts/components/ContactTasksTab.vue'; // «Pendientes»
import ClientPendingLine from 'dashboard/routes/dashboard/contacts/components/ClientPendingLine.vue';
import CaseTasksAPI from 'dashboard/api/caseTasks';
import TaskReportsList from 'dashboard/views/gestorTickets/tasks/TaskReportsList.vue'; // lo concluido, en la Bitácora
import OrganizationAddresses from './OrganizationAddresses.vue'; // domicilio y consignatarios (CRM Zeus)
import CrmzeusLinkCard from './CrmzeusLinkCard.vue'; // CrmZeus E4: liga, último envío y «Reintentar»
import ClientPortalLinkButton from 'dashboard/components/clientPortal/ClientPortalLinkButton.vue'; // portal del cliente (botón, 2026-12-09)
import ClientObligationsCard from 'dashboard/views/obligations/ClientObligationsCard.vue'; // Plan-Organizador-Sectores F2
import ClientPaymentsCard from 'dashboard/views/clientPayments/ClientPaymentsCard.vue'; // F2 · Pagos del cliente
import ClientDeadlinesPanel from 'dashboard/views/clientDeadlines/ClientDeadlinesPanel.vue'; // Vencimientos del cliente
import ClientFilesPanel from 'dashboard/components/clientFiles/ClientFilesPanel.vue'; // Expediente del cliente (2026-12-10)
import {
  formatDate,
  organizationAccess,
  stageChipClass,
} from './organizationHelpers';
import {
  visibleGroups,
  activeGroupFor,
  activeTabFor,
  queryFor,
} from 'dashboard/helper/groupedTabs';

// Lo de sus contactos (OrganizationActivity), cada uno como sub-pestaña.
const ACTIVITY_TABS = [
  'opportunities',
  'cases',
  'quotes',
  'contracts',
  'assets',
];
// Las pestañas por área y sus partes (sub-pestañas), en orden.
const GROUPS = [
  { key: 'contacts', subs: [] },
  { key: 'tasks', subs: [] }, // «Pendientes» (2026-12-11)
  { key: 'addresses', subs: [] }, // Migración CRM Zeus F3
  { key: 'sales', subs: ['opportunities', 'quotes', 'contracts'] },
  { key: 'service', subs: ['cases', 'assets'] },
  { key: 'compliance', subs: ['obligations', 'payments', 'deadlines'] },
  { key: 'files', subs: [] }, // Expediente del cliente: los de sus contactos y sus casos
  { key: 'history', subs: [] },
];
// La capacidad de cada parte de Obligaciones.
const SUB_CAPABILITIES = {
  obligations: ['obligations', 'client_documents'],
  payments: ['client_payments'],
  deadlines: ['client_deadlines'],
};

import SurveyOpinion from 'dashboard/components/surveys/SurveyOpinion.vue'; // Plan-Encuestas

export default {
  name: 'OrganizationDetail',
  components: {
    InternalUseTag,
    Spinner,
    SurveyOpinion,
    ContactPicker,
    OrganizationForm,
    OrganizationActivity,
    ContactAssetsTab,
    ContactContractsTab,
    CaseTicketInternalModal,
    ContactTasksTab,
    ClientPendingLine,
    TaskReportsList,
    ClientFilesPanel,
    ClientPortalLinkButton,
    OrganizationAddresses,
    CrmzeusLinkCard,
    ClientObligationsCard,
    ClientPaymentsCard,
    ClientDeadlinesPanel,
  },
  data() {
    return {
      organization: null,
      loading: true,
      showForm: false,
      // Alta de un caso de la organización: '' cualquiera, 'commercial' oportunidad; null cerrado.
      newCaseClass: null,
      picked: null,
      busy: false,
      summary: null,
      pendingSummary: null, // «Pendientes»: su cuenta y la línea de Contactos
      // Confirmación de «Convertir a cliente» / «Regresar a prospecto»
      confirmStage: false,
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
      currentUser: 'getCurrentUser',
      accountId: 'getCurrentAccountId',
      hasCapability: 'accounts/hasCapability',
    }),
    // Las áreas con sus partes; Obligaciones solo con lo que tenga prendido (sin nada, no sale).
    groups() {
      return visibleGroups(
        GROUPS,
        sub =>
          !SUB_CAPABILITIES[sub] ||
          SUB_CAPABILITIES[sub].some(key =>
            this.hasCapability(this.accountId, key)
          )
      );
    },
    tabs() {
      return this.groups.map(group => ({
        key: group.key,
        name:
          group.key === 'contacts'
            ? this.$t('ORGANIZATIONS.CONTACTS', {
                count: this.organization
                  ? this.organization.contacts.length
                  : 0,
              })
            : this.$t(`ORGANIZATIONS.DETAIL_GROUPS.${group.key}`),
        count:
          group.key === 'tasks' && this.pendingSummary
            ? this.pendingSummary.total || 0
            : 0,
      }));
    },
    activeGroup() {
      return activeGroupFor(this.groups, this.$route.query);
    },
    activeTab() {
      return activeTabFor(this.activeGroup, this.$route.query);
    },
    activeTabIndex() {
      return this.groups.indexOf(this.activeGroup);
    },
    subTabs() {
      return this.activeGroup.subs.map(key => ({
        key,
        name: this.$t(`ORGANIZATIONS.DETAIL_TABS.${key}`),
        count:
          this.summary && ACTIVITY_TABS.includes(key)
            ? (this.summary[key] || []).length
            : null,
      }));
    },
    isActivityTab() {
      return ACTIVITY_TABS.includes(this.activeTab);
    },
    access() {
      return organizationAccess(this.currentUser, this.$route.params.accountId);
    },
    organizationId() {
      return Number(this.$route.params.organizationId);
    },
    isCustomer() {
      return this.organization.stage === 'customer';
    },
    // CrmZeus E2: ligado como cliente en Kontrolya CRM Administrativo no regresa a prospecto.
    crmzeusLinked() {
      return !!this.organization.crmzeus?.crmzeus_id;
    },
    // CrmZeus E4: el recuadro de la liga, con liga o con error del último envío.
    showCrmzeus() {
      return this.crmzeusLinked || !!this.organization.crmzeus?.crmzeus_error;
    },
    rows() {
      const org = this.organization;
      return [
        { key: 'LEGAL_NAME', value: org.legal_name },
        { key: 'KEY', value: org.key },
        { key: 'TAX_ID', value: org.tax_id },
        {
          key: 'STATUS',
          value:
            org.status && org.status !== 'active'
              ? this.$t(`CRM_ZEUS.STATUS.${org.status.toUpperCase()}`)
              : null,
        },
        { key: 'INDUSTRY', value: org.industry_name },
        {
          key: 'CUSTOMER_TYPE',
          value: org.customer_type && org.customer_type.name,
        },
        { key: 'RATING', value: org.rating && org.rating.name },
        { key: 'ZONE', value: org.zone && org.zone.name },
        { key: 'COLLECTOR', value: org.collector && org.collector.name },
        {
          key: 'CREDIT_LIMIT',
          value: Number(org.credit_limit)
            ? Number(org.credit_limit).toLocaleString()
            : null,
        },
        { key: 'EMAIL', value: org.email },
        { key: 'WEBSITE', value: org.website },
        { key: 'EMAIL_DOMAIN', value: org.email_domain },
        { key: 'PHONE', value: org.phone_number },
        {
          key: 'ADDRESS',
          value:
            ((org.addresses || []).find(a => a.is_primary) || {})
              .full_address || org.address,
        },
        { key: 'OWNER', value: org.owner && org.owner.name },
        { key: 'PROSPECT_SINCE', value: formatDate(org.became_prospect_at) },
        { key: 'CUSTOMER_SINCE', value: formatDate(org.became_customer_at) },
        { key: 'NOTES', value: org.notes },
      ].filter(row => row.value);
    },
  },
  watch: {
    organizationId: 'fetch',
    // Al elegir un contacto en el buscador, se liga.
    picked(contact) {
      if (contact) this.addContact(contact);
    },
  },
  mounted() {
    this.fetch();
  },
  methods: {
    openTab(index) {
      const { key } = this.groups[index];
      if (key === this.activeGroup.key) return;
      this.$router.replace({
        query: queryFor(this.groups, key, this.$route.query),
      });
    },
    openSub(key) {
      if (key === this.activeTab) return;
      this.$router.replace({
        query: queryFor(this.groups, key, this.$route.query),
      });
    },
    stageChipClass,
    formatDate,
    async fetch() {
      this.loading = true;
      try {
        const { data } = await OrganizationsAPI.find(this.organizationId);
        this.organization = data.organization;
      } catch {
        this.organization = null;
      } finally {
        this.loading = false;
      }
      this.fetchSummary();
      this.fetchPending();
    },
    async fetchPending() {
      try {
        const { data } = await CaseTasksAPI.clientPending({
          organization_id: this.organizationId,
        });
        this.pendingSummary = data.pending;
      } catch {
        this.pendingSummary = null;
      }
    },
    // Lo de sus contactos, una vez: los números de las sub-pestañas y cada lista (OrganizationActivity).
    async fetchSummary() {
      try {
        const { data } = await OrganizationsAPI.summary(this.organizationId);
        this.summary = data;
      } catch {
        this.summary = null;
      }
    },
    async run(request) {
      this.busy = true;
      try {
        const { data } = await request();
        this.organization = data.organization;
        // CrmZeus E2: catálogos que no existían en CRMZeus y se mandaron con su predeterminada.
        useAlert(
          data.crmzeus_notes?.length
            ? this.$t('ORGANIZATIONS.CRMZEUS_NOTES', {
                notes: data.crmzeus_notes.join('; '),
              })
            : this.$t('ORGANIZATIONS.SAVED')
        );
      } catch (error) {
        useAlert(
          error?.response?.data?.error || this.$t('ORGANIZATIONS.ERROR')
        );
      } finally {
        this.busy = false;
      }
    },
    // Se confirma antes de cambiar la etapa (queda en la bitácora).
    changeStage() {
      this.confirmStage = false;
      const stage = this.isCustomer ? 'prospect' : 'customer';
      this.run(() => OrganizationsAPI.changeStage(this.organizationId, stage));
    },
    async addContact(contact) {
      await this.run(() =>
        OrganizationsAPI.addContact(this.organizationId, contact.id)
      );
      this.picked = null;
    },
    // Su contacto principal: a él van los avisos de lo que es de la organización y no tiene contacto.
    setPrimary(contact) {
      const id =
        this.organization.primary_contact_id === contact.id ? null : contact.id;
      this.run(() =>
        OrganizationsAPI.update(this.organizationId, {
          primary_contact_id: id,
        })
      );
    },
    onCaseCreated() {
      this.newCaseClass = null;
      this.fetchSummary();
    },
    removeContact(contact) {
      // eslint-disable-next-line no-alert
      const ok = window.confirm(
        this.$t(
          contact.related
            ? 'ORGANIZATIONS.RELATED.REMOVE_HERE_CONFIRM'
            : 'ORGANIZATIONS.REMOVE_CONTACT_CONFIRM',
          { name: contact.name }
        )
      );
      if (!ok) return;
      // 2026-12-09: el que también trabaja aquí solo deja de estar relacionado (su organización principal no cambia).
      this.run(() =>
        contact.related
          ? ContactAPI.removeOrganizationLink(contact.id, contact.link_id)
          : OrganizationsAPI.removeContact(this.organizationId, contact.id)
      );
    },
    contactEventText(event) {
      const d = event.data;
      if (event.action === 'contact_joined') {
        return this.$t(
          d.moved
            ? 'ORGANIZATIONS.EVENTS.JOINED_WITH'
            : 'ORGANIZATIONS.EVENTS.JOINED',
          { contact: d.contact_name, from: d.from }
        );
      }
      const to = d.to || this.$t('ORGANIZATIONS.EVENTS.NOWHERE');
      return d.moved
        ? this.$t('ORGANIZATIONS.EVENTS.LEFT_WITH', {
            contact: d.contact_name,
            to,
          })
        : this.$t('ORGANIZATIONS.EVENTS.LEFT', {
            contact: d.contact_name,
            to,
            replacement: d.replacement_name,
          });
    },
    async destroy() {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.$t('ORGANIZATIONS.DELETE_CONFIRM'))) return;
      try {
        await OrganizationsAPI.remove(this.organizationId);
        useAlert(this.$t('ORGANIZATIONS.DELETED'));
        this.$router.push({
          name: 'organizations_list',
          params: { accountId: this.$route.params.accountId },
        });
      } catch {
        useAlert(this.$t('ORGANIZATIONS.ERROR'));
      }
    },
    openContact(contact) {
      this.$router.push({
        name: 'contact_profile_dashboard',
        params: {
          accountId: this.$route.params.accountId,
          contactId: contact.id,
        },
      });
    },
    onSaved(organization) {
      this.showForm = false;
      this.organization = { ...this.organization, ...organization };
    },
    // CrmZeus E4: lo que regresa POST crmzeus_sync (desde «Reintentar» o al guardar el domicilio principal).
    onCrmzeusSynced({ key, crmzeus }) {
      if (!crmzeus) return;
      this.organization = {
        ...this.organization,
        crmzeus,
        key: key ?? this.organization.key,
      };
    },
    // «Pasó de Prospecto a Cliente» o «Se creó como Prospecto», y el motivo si fue automático.
    // «Luis se fue a Globex (sus cosas quedan aquí con Ana)» / «Luis llegó desde Acme».
    eventText(event) {
      const { from, to, reason } = event.data || {};
      if (event.action === 'contact_left' || event.action === 'contact_joined')
        return this.contactEventText(event);
      // CrmZeus E5: «Actualizado desde Kontrolya CRM Administrativo (3 datos)», «Registrado desde…» (alta) o
      // «Ligado desde…» (ya existía sin ligar), y lo que no se pudo tomar.
      if (event.action === 'crmzeus_update') {
        const { fields = [], notes = [], mode } = event.data || {};
        const key = { created: 'CRMZEUS_CREATED', linked: 'CRMZEUS_LINKED' };
        const updated = this.$t(
          `ORGANIZATIONS.EVENTS.${key[mode] || 'CRMZEUS_UPDATE'}`,
          { count: fields.length }
        );
        return notes.length ? `${updated}. ${notes.join('. ')}` : updated;
      }
      const text =
        event.action === 'created'
          ? this.$t('ORGANIZATIONS.EVENTS.CREATED', {
              to: this.$t(`ORGANIZATIONS.STAGES.${to}`),
            })
          : this.$t('ORGANIZATIONS.EVENTS.STAGE', {
              from: this.$t(`ORGANIZATIONS.STAGES.${from}`),
              to: this.$t(`ORGANIZATIONS.STAGES.${to}`),
            });
      return reason
        ? `${text} (${this.$t(`ORGANIZATIONS.RULES.REASONS.${reason}`)})`
        : text;
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 w-full h-full overflow-hidden bg-white dark:bg-slate-900"
  >
    <Spinner v-if="loading" class="mt-8" />
    <p
      v-else-if="!organization"
      class="py-12 text-sm text-center text-slate-500 dark:text-slate-400"
    >
      {{ $t('ORGANIZATIONS.NOT_FOUND') }}
    </p>
    <template v-else>
      <header
        class="flex flex-wrap items-start justify-between gap-3 px-6 pt-5 pb-3 border-b border-slate-50 dark:border-slate-800"
      >
        <div>
          <router-link
            :to="{
              name: 'organizations_list',
              params: { accountId: $route.params.accountId },
            }"
            class="inline-flex items-center gap-1 text-xs text-slate-500 hover:underline"
          >
            <fluent-icon icon="chevron-left" size="12" />
            {{ $t('ORGANIZATIONS.TITLE') }}
          </router-link>
          <h1
            class="flex items-center gap-2 m-0 text-xl font-bold text-slate-800 dark:text-slate-100"
          >
            {{ organization.name }}
            <span
              class="px-2 py-0.5 text-xs font-medium rounded-full"
              :class="stageChipClass(organization.stage)"
            >
              {{ $t(`ORGANIZATIONS.STAGES.${organization.stage}`) }}
            </span>
            <InternalUseTag v-if="organization.internal_use" />
          </h1>
          <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
            {{ $t(`ORGANIZATIONS.KINDS.${organization.kind}`) }}
          </p>
        </div>
        <div class="flex items-center gap-2">
          <!-- Portal del cliente (2026-12-09): un botón con su menú, en lugar del cuadro de la columna -->
          <ClientPortalLinkButton
            :owner="{ organization_id: organizationId }"
            :can-edit="access.canEdit"
          />
          <woot-button
            v-if="access.canEdit && !distributor"
            size="small"
            :color-scheme="isCustomer ? 'secondary' : 'success'"
            :variant="isCustomer ? 'smooth' : 'solid'"
            :is-loading="busy"
            :disabled="isCustomer && crmzeusLinked"
            :title="
              isCustomer && crmzeusLinked
                ? $t('ORGANIZATIONS.CRMZEUS_LINKED')
                : ''
            "
            @click="confirmStage = true"
          >
            {{
              isCustomer
                ? $t('ORGANIZATIONS.BACK_TO_PROSPECT')
                : $t('ORGANIZATIONS.CONVERT_CUSTOMER')
            }}
          </woot-button>
          <woot-button
            v-if="access.canEdit"
            size="small"
            variant="smooth"
            color-scheme="secondary"
            icon="edit"
            @click="showForm = true"
          >
            {{ $t('ORGANIZATIONS.EDIT') }}
          </woot-button>
          <woot-button
            v-if="access.canEdit && access.canDelete"
            size="small"
            variant="clear"
            color-scheme="alert"
            icon="delete"
            :title="$t('ORGANIZATIONS.DELETE')"
            @click="destroy"
          />
        </div>
      </header>

      <div
        class="flex flex-col flex-1 min-h-0 overflow-y-auto md:overflow-hidden md:flex-row"
      >
        <!-- Datos -->
        <aside
          class="flex-shrink-0 p-4 border-b md:w-80 md:overflow-y-auto md:border-b-0 ltr:md:border-r rtl:md:border-l border-slate-50 dark:border-slate-800/50"
        >
          <h3
            class="mb-2 text-xs font-semibold tracking-wide uppercase text-slate-500 dark:text-slate-400"
          >
            {{ $t('ORGANIZATIONS.DATA') }}
          </h3>
          <dl class="flex flex-col gap-2 m-0">
            <div
              v-for="row in rows"
              :key="row.key"
              class="grid grid-cols-[7.5rem_1fr] gap-2 text-sm"
            >
              <dt class="text-slate-500 dark:text-slate-400">
                {{ $t(`ORGANIZATIONS.FIELDS.${row.key}`) }}
              </dt>
              <dd
                class="m-0 break-words whitespace-pre-line text-slate-800 dark:text-slate-100"
              >
                {{ row.value }}
              </dd>
            </div>
          </dl>
          <CrmzeusLinkCard
            v-if="showCrmzeus"
            :organization="organization"
            :can-edit="access.canEdit && !distributor"
            @synced="onCrmzeusSynced"
          />
          <!-- Portal del cliente: desde 2026-12-09 es un botón arriba (ClientPortalLinkButton) -->
        </aside>

        <main class="flex flex-col flex-1 min-w-0 min-h-0">
          <woot-tabs :index="activeTabIndex" class="px-4" @change="openTab">
            <woot-tabs-item
              v-for="tab in tabs"
              :key="tab.key"
              :name="tab.name"
              :count="tab.count"
              :show-badge="tab.count > 0"
            />
          </woot-tabs>
          <div class="flex-1 p-4 md:overflow-y-auto">
            <!-- Las partes del área -->
            <nav v-if="subTabs.length > 1" class="flex flex-wrap gap-1 mb-3">
              <button
                v-for="item in subTabs"
                :key="item.key"
                type="button"
                class="flex items-center gap-1.5 px-3 py-1.5 text-sm rounded-md"
                :class="
                  activeTab === item.key
                    ? 'bg-woot-50 text-woot-700 font-semibold dark:bg-woot-800 dark:text-woot-100'
                    : 'text-slate-600 hover:bg-slate-50 dark:text-slate-300 dark:hover:bg-slate-800'
                "
                :data-test="`org-sub-${item.key}`"
                @click="openSub(item.key)"
              >
                {{ item.name }}
                <span v-if="item.count !== null" class="text-xs opacity-70">
                  {{ item.count }}
                </span>
              </button>
            </nav>
            <!-- Domicilio y consignatarios (Migración CRM Zeus F3) -->
            <OrganizationAddresses
              v-if="activeTab === 'addresses'"
              :organization-id="organizationId"
              :can-edit="access.canEdit"
              @crmzeusSynced="onCrmzeusSynced"
            />
            <!-- Contactos ligados -->
            <section v-if="activeTab === 'contacts'">
              <!-- Qué onda con sus tareas (abre «Pendientes») -->
              <ClientPendingLine
                class="mb-4"
                :summary="pendingSummary"
                :organization-id="organization.id"
                @open="openSub('tasks')"
              />
              <!-- Plan-Encuestas — la opinión de los contactos de la organización -->
              <SurveyOpinion class="mb-4" :organization-id="organization.id" />
              <p
                v-if="!organization.contacts.length"
                class="m-0 mb-2 text-sm text-slate-500"
              >
                {{ $t('ORGANIZATIONS.NO_CONTACTS') }}
              </p>
              <ul class="flex flex-col gap-1 p-0 m-0 mb-3 list-none">
                <li
                  v-for="contact in organization.contacts"
                  :key="contact.id"
                  class="flex items-center gap-2 px-3 py-2 text-sm rounded-md bg-slate-25 dark:bg-slate-800"
                >
                  <button
                    type="button"
                    class="p-0 font-medium text-left text-woot-600 dark:text-woot-300 hover:underline"
                    @click="openContact(contact)"
                  >
                    {{ contact.name }}
                  </button>
                  <span class="text-xs text-slate-500 truncate">
                    {{ contact.email || contact.phone_number }}
                  </span>
                  <span
                    v-if="contact.related"
                    class="px-1.5 text-xs rounded bg-slate-100 text-slate-600 dark:bg-slate-700 dark:text-slate-200"
                    data-test="related-contact"
                  >
                    {{
                      contact.role
                        ? $t('ORGANIZATIONS.RELATED.HERE_ROLE', {
                            role: contact.role,
                          })
                        : $t('ORGANIZATIONS.RELATED.HERE')
                    }}
                  </span>
                  <button
                    v-if="
                      !contact.related &&
                      (access.canEdit ||
                        organization.primary_contact_id === contact.id)
                    "
                    type="button"
                    class="px-1.5 text-xs rounded"
                    :class="
                      organization.primary_contact_id === contact.id
                        ? 'bg-woot-50 text-woot-700 dark:bg-woot-800 dark:text-woot-100'
                        : 'text-slate-400 hover:text-woot-600'
                    "
                    :title="$t('ORGANIZATIONS.PRIMARY_HINT')"
                    :disabled="!access.canEdit"
                    @click="setPrimary(contact)"
                  >
                    {{
                      organization.primary_contact_id === contact.id
                        ? $t('ORGANIZATIONS.PRIMARY')
                        : $t('ORGANIZATIONS.MAKE_PRIMARY')
                    }}
                  </button>
                  <woot-button
                    v-if="access.canEdit"
                    class="ml-auto"
                    size="tiny"
                    variant="clear"
                    color-scheme="secondary"
                    icon="dismiss"
                    :title="$t('ORGANIZATIONS.REMOVE_CONTACT')"
                    @click="removeContact(contact)"
                  />
                </li>
              </ul>
              <div v-if="access.canEdit" class="max-w-md">
                <span class="text-xs text-slate-500">
                  {{ $t('ORGANIZATIONS.ADD_CONTACT') }}
                </span>
                <ContactPicker v-model="picked" />
              </div>
            </section>

            <!-- Equipos (2026-12-07): los de sus contactos y los de la empresa; se agregan y editan aquí -->
            <ContactAssetsTab
              v-else-if="activeTab === 'assets'"
              :organization-id="organizationId"
              :contacts="organization.contacts"
              :primary-contact-id="organization.primary_contact_id"
            />

            <!-- Contratos (2026-12-07): los de sus contactos y los de la empresa; se dan de alta y editan aquí -->
            <ContactContractsTab
              v-else-if="activeTab === 'contracts'"
              :organization-id="organizationId"
            />

            <!-- Casos y oportunidades de la organización: con o sin contacto (2026-12-07) -->
            <div
              v-if="['cases', 'opportunities'].includes(activeTab)"
              class="flex justify-end mb-2"
            >
              <woot-button
                size="small"
                icon="add"
                @click="
                  newCaseClass =
                    activeTab === 'opportunities' ? 'commercial' : ''
                "
              >
                {{
                  activeTab === 'opportunities'
                    ? $t('ORGANIZATIONS.NEW_OPPORTUNITY')
                    : $t('ORGANIZATIONS.NEW_CASE')
                }}
              </woot-button>
            </div>
            <CaseTicketInternalModal
              v-if="newCaseClass !== null"
              show
              :case-class="newCaseClass"
              :preset-organization="{
                id: organization.id,
                name: organization.name,
              }"
              @created="onCaseCreated"
              @close="newCaseClass = null"
            />

            <!-- Plan-Organizaciones O2 — lo de todos sus contactos, una parte por pestaña -->
            <OrganizationActivity
              v-else-if="isActivityTab"
              :organization-id="organizationId"
              :section="activeTab"
              :preloaded="summary"
            />

            <!-- «Pendientes»: sus tareas y las de sus contactos, con caso o sin él -->
            <ContactTasksTab
              v-else-if="activeTab === 'tasks'"
              :organization-id="organizationId"
              :organization-record="organization"
              :contacts="organization.contacts"
              :show-history="false"
              @summary="pendingSummary = $event"
            />

            <!-- Plan-Organizador-Sectores F2 — obligaciones y documentos que manda -->
            <ClientObligationsCard
              v-else-if="activeTab === 'obligations'"
              :organization-id="organizationId"
              :contacts="organization.contacts"
              :can-edit="access.canEdit"
            />

            <!-- Pagos que tiene que hacer (con su comprobante en el portal) -->
            <ClientPaymentsCard
              v-else-if="activeTab === 'payments'"
              :organization-id="organizationId"
              :contacts="organization.contacts"
              :can-edit="access.canEdit"
            />

            <!-- Vencimientos del cliente: e.firma, CSD… -->
            <ClientDeadlinesPanel
              v-else-if="activeTab === 'deadlines'"
              :organization-id="organizationId"
              :can-edit="access.canEdit"
            />

            <!-- Archivos (expediente del cliente) -->
            <ClientFilesPanel
              v-else-if="activeTab === 'files'"
              :organization-id="organizationId"
            />

            <!-- Bitácora -->
            <section v-else-if="activeTab === 'history'">
              <p
                v-if="!organization.events.length"
                class="m-0 text-sm text-slate-500"
              >
                {{ $t('ORGANIZATIONS.ACTIVITY.EMPTY') }}
              </p>
              <ul class="flex flex-col gap-1 p-0 m-0 text-sm list-none">
                <li
                  v-for="event in organization.events"
                  :key="event.id"
                  class="text-slate-600 dark:text-slate-300"
                >
                  <span class="text-xs text-slate-500">
                    {{ formatDate(event.created_at) }}
                  </span>
                  · {{ eventText(event) }}
                  <template v-if="event.user">
                    · {{ event.user.name }}
                  </template>
                </li>
              </ul>
              <!-- Lo concluido de sus tareas (antes al pie de Servicio › Tareas) -->
              <h4
                class="mt-6 mb-2 text-xs font-semibold tracking-wide uppercase text-slate-500 dark:text-slate-400"
              >
                {{ $t('TASK_REPORT.HISTORY') }}
              </h4>
              <TaskReportsList :filters="{ organization_id: organizationId }" />
            </section>
          </div>
        </main>
      </div>

      <OrganizationForm
        :show="showForm"
        :organization="organization"
        @close="showForm = false"
        @saved="onSaved"
      />
      <woot-modal
        v-if="confirmStage"
        show
        :on-close="() => (confirmStage = false)"
      >
        <woot-modal-header
          :header-title="
            isCustomer
              ? $t('ORGANIZATIONS.BACK_TO_PROSPECT')
              : $t('ORGANIZATIONS.CONVERT_CUSTOMER')
          "
          :header-content="
            $t(
              isCustomer
                ? 'ORGANIZATIONS.STAGE_CONFIRM.TO_PROSPECT'
                : 'ORGANIZATIONS.STAGE_CONFIRM.TO_CUSTOMER',
              { name: organization.name }
            )
          "
        />
        <div class="flex justify-end gap-2 px-8 pb-6">
          <woot-button variant="clear" @click="confirmStage = false">
            {{ $t('ORGANIZATIONS.STAGE_CONFIRM.CANCEL') }}
          </woot-button>
          <woot-button
            :color-scheme="isCustomer ? 'primary' : 'success'"
            :is-loading="busy"
            @click="changeStage"
          >
            {{
              isCustomer
                ? $t('ORGANIZATIONS.STAGE_CONFIRM.YES_PROSPECT')
                : $t('ORGANIZATIONS.STAGE_CONFIRM.YES_CUSTOMER')
            }}
          </woot-button>
        </div>
      </woot-modal>
    </template>
  </div>
</template>
