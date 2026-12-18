<!--
  Página del contacto (reacomodo 2026-10-24): a lo ancho en vez de una columna.
    · Encabezado: nombre, medios de contacto, responsable fijo, etiquetas y
      acciones con nombre (ContactInfo con layout="header").
    · Columna «Datos»: datos fijos y atributos personalizados, siempre a la vista.
    · Pestañas (2026-12-01, por área como la organización y el menú): Resumen · Pendientes · Conversaciones ·
      Ventas (Cotizaciones, Contratos, Eventos) · Servicio (Casos, Equipos) · Notas. «Pendientes» (2026-12-11,
      antes Servicio › Tareas) lleva su cuenta y conserva la clave `tasks` (?tab=tasks de antes sigue sirviendo). Lo elegido queda
      en la dirección (?tab=área&sub=parte); ?tab= con una parte (ligas de antes, el Resumen) abre su área.
      Cotizaciones, Casos, Tareas y Equipos solo con case_management (Equipos: Plan-Trabajo-Campo R4).
  En pantallas angostas las tres partes quedan una debajo de otra.
-->
<script>
import { mapGetters } from 'vuex';
import ContactInfo from 'dashboard/routes/dashboard/conversation/contact/ContactInfo.vue';
import ContactConversations from 'dashboard/routes/dashboard/conversation/ContactConversations.vue';
import ContactNotes from 'dashboard/modules/notes/NotesOnContactPage.vue';
import SettingsHeader from '../../settings/SettingsHeader.vue';
import Spinner from 'shared/components/Spinner.vue';
import ContactDataColumn from '../components/ContactDataColumn.vue';
import ContactFollowUpAction from '../components/ContactFollowUpAction.vue'; // Seguimiento IA
import ContactSummaryTab from '../components/ContactSummaryTab.vue';
import ContactCasesTab from '../components/ContactCasesTab.vue';
import ContactTasksTab from '../components/ContactTasksTab.vue'; // «Pendientes»
import CaseTasksAPI from 'dashboard/api/caseTasks';
import ContactAssetsTab from '../components/ContactAssetsTab.vue';
import ContactQuotesTab from '../components/ContactQuotesTab.vue';
import ContactContractsTab from '../components/ContactContractsTab.vue'; // Plan-Contratos R1
import ContactEventsTab from '../components/ContactEventsTab.vue'; // Plan-Eventos E1
import ContactSurveysTab from '../components/ContactSurveysTab.vue'; // Plan-Encuestas (2026-12-08)
import ClientFilesPanel from 'dashboard/components/clientFiles/ClientFilesPanel.vue'; // Expediente del cliente (2026-12-10)
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import {
  visibleGroups,
  activeGroupFor,
  activeTabFor,
  queryFor,
} from 'dashboard/helper/groupedTabs';

const CASE_TABS = ['cases', 'quotes', 'tasks', 'assets'];
// Las pestañas por área y sus partes (sub-pestañas), en orden.
const GROUPS = [
  { key: 'summary', subs: [] },
  { key: 'tasks', subs: [] }, // «Pendientes» (2026-12-11)
  { key: 'conversations', subs: [] },
  { key: 'sales', subs: ['quotes', 'contracts', 'events'] },
  { key: 'service', subs: ['cases', 'assets'] },
  { key: 'notes', subs: [] },
  { key: 'files', subs: [] }, // Expediente del cliente: los suyos y los de sus casos
  // Plan-Encuestas (2026-12-08): lo que ha contestado, con el diagnóstico de Dali (solo con el módulo Encuestas).
  { key: 'surveys', subs: [] },
];

export default {
  components: {
    ContactInfo,
    ContactConversations,
    ContactNotes,
    SettingsHeader,
    Spinner,
    ContactDataColumn,
    ContactFollowUpAction,
    ContactSummaryTab,
    ContactCasesTab,
    ContactTasksTab,
    ContactAssetsTab,
    ContactQuotesTab,
    ContactContractsTab,
    ContactEventsTab,
    ContactSurveysTab,
    ClientFilesPanel,
  },
  // Si se llegó desde otra pantalla de la app, «Regresar» vuelve ahí (con sus
  // filtros); abierto directo (enlace, pestaña nueva) va a la lista de contactos.
  beforeRouteEnter(to, from, next) {
    next(vm => {
      vm.cameFromApp = !!from.name;
    });
  },
  props: {
    contactId: {
      type: [String, Number],
      required: true,
    },
  },
  data() {
    return { cameFromApp: false, pendingCount: 0 };
  },
  computed: {
    ...mapGetters({
      uiFlags: 'contacts/getUIFlags',
      accountId: 'getCurrentAccountId',
      isFeatureEnabledonAccount: 'accounts/isFeatureEnabledonAccount',
    }),
    hasCases() {
      return this.isFeatureEnabledonAccount(
        this.accountId,
        FEATURE_FLAGS.CASE_MANAGEMENT
      );
    },
    // Las áreas con sus partes (sin case_management no salen las de casos; un área vacía no sale).
    hasSurveys() {
      return this.$store.getters['accounts/hasCapability'](
        this.accountId,
        'surveys'
      );
    },
    groups() {
      return visibleGroups(
        GROUPS.filter(
          group =>
            (group.key !== 'surveys' || this.hasSurveys) &&
            (group.key !== 'tasks' || this.hasCases)
        ),
        key => this.hasCases || !CASE_TABS.includes(key)
      );
    },
    tabs() {
      return this.groups.map(group => ({
        key: group.key,
        name: this.$t(`CONTACT_PAGE.TABS.${group.key.toUpperCase()}`),
        count: group.key === 'tasks' ? this.pendingCount : 0,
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
        name: this.$t(`CONTACT_PAGE.TABS.${key.toUpperCase()}`),
      }));
    },
    contact() {
      return this.$store.getters['contacts/getContact'](this.contactId);
    },
    numericContactId() {
      return Number(this.contactId);
    },
    // '' = BackButton regresa con el historial.
    backUrl() {
      if (this.cameFromApp) return '';
      return `/app/accounts/${this.$route.params.accountId}/contacts`;
    },
    backLabel() {
      return this.cameFromApp
        ? this.$t('CONTACT_PAGE.BACK')
        : this.$t('CONTACT_PROFILE.BACK_BUTTON');
    },
  },
  watch: {
    // 2026-12-16: la lupa de arriba (y cualquier liga) puede llevar de un contacto a otro sin salir de la ficha: el
    // componente se reutiliza, así que el contacto nuevo se pide aquí o la ficha se queda en blanco.
    contactId() {
      this.fetchContactDetails();
      this.fetchPendingCount();
    },
  },
  mounted() {
    this.fetchContactDetails();
    this.fetchPendingCount();
  },
  methods: {
    onClickTabChange(index) {
      const { key } = this.groups[index];
      if (key === this.activeGroup.key) return;
      this.$router.replace({
        query: queryFor(this.groups, key, this.$route.query),
      });
    },
    // Un área o una parte (el Resumen manda partes: «cases», «notes»…).
    openTab(key) {
      if (key === this.activeTab) return;
      this.$router.replace({
        query: queryFor(this.groups, key, this.$route.query),
      });
    },
    // La cuenta de «Pendientes» en la pestaña (la pestaña la actualiza al cambiar algo).
    async fetchPendingCount() {
      if (!this.hasCases) return;
      try {
        const { data } = await CaseTasksAPI.clientPending({
          contact_id: this.numericContactId,
        });
        this.pendingCount = data.pending.total || 0;
      } catch {
        this.pendingCount = 0;
      }
    },
    fetchContactDetails() {
      const { contactId: id } = this;
      this.$store.dispatch('contacts/show', { id });
    },
  },
};
</script>

<template>
  <div
    class="flex flex-col flex-1 h-full m-0 overflow-hidden bg-white dark:bg-slate-900"
  >
    <SettingsHeader
      button-route="new"
      header-title=""
      show-back-button
      :back-button-label="backLabel"
      :back-url="backUrl"
      :show-new-button="false"
    />

    <div v-if="uiFlags.isFetchingItem" class="h-full p-4 text-base text-center">
      <Spinner size="" />
      <span>{{ $t('CONTACT_PROFILE.LOADING') }}</span>
    </div>
    <div
      v-else-if="contact.id"
      :key="numericContactId"
      class="flex flex-col flex-1 min-h-0 overflow-y-auto md:overflow-hidden"
    >
      <ContactInfo
        layout="header"
        :contact="contact"
        :show-close-button="false"
        conversation-id=""
      />
      <div class="flex flex-col flex-1 min-h-0 md:flex-row">
        <aside
          class="flex-shrink-0 border-b md:w-80 md:overflow-y-auto md:border-b-0 ltr:md:border-r rtl:md:border-l border-slate-50 dark:border-slate-800/50"
        >
          <ContactFollowUpAction :contact-id="numericContactId" />
          <!-- Portal del cliente: desde 2026-12-09 es un botón arriba (ClientPortalLinkButton en ContactInfo) -->
          <ContactDataColumn :contact="contact" />
        </aside>
        <main class="flex flex-col flex-1 min-w-0 min-h-0">
          <woot-tabs
            :index="activeTabIndex"
            class="px-4"
            @change="onClickTabChange"
          >
            <woot-tabs-item
              v-for="tab in tabs"
              :key="tab.key"
              :name="tab.name"
              :count="tab.count"
              :show-badge="tab.count > 0"
            />
          </woot-tabs>
          <div
            class="flex-1 p-4 md:overflow-y-auto bg-slate-25 dark:bg-slate-800"
          >
            <!-- Las partes del área -->
            <nav v-if="subTabs.length > 1" class="flex flex-wrap gap-1 mb-3">
              <button
                v-for="item in subTabs"
                :key="item.key"
                type="button"
                class="px-3 py-1.5 text-sm rounded-md"
                :class="
                  activeTab === item.key
                    ? 'bg-woot-50 text-woot-700 font-semibold dark:bg-woot-800 dark:text-woot-100'
                    : 'text-slate-600 hover:bg-slate-50 dark:text-slate-300 dark:hover:bg-slate-700'
                "
                :data-test="`contact-sub-${item.key}`"
                @click="openTab(item.key)"
              >
                {{ item.name }}
              </button>
            </nav>
            <ContactSummaryTab
              v-if="activeTab === 'summary'"
              :contact-id="numericContactId"
              :show-pending="hasCases"
              @openTab="openTab"
            />
            <ContactConversations
              v-else-if="activeTab === 'conversations'"
              :contact-id="numericContactId"
              conversation-id=""
            />
            <ContactCasesTab
              v-else-if="activeTab === 'cases'"
              :contact-id="numericContactId"
            />
            <ContactQuotesTab
              v-else-if="activeTab === 'quotes'"
              :contact-id="numericContactId"
            />
            <ContactTasksTab
              v-else-if="activeTab === 'tasks'"
              :contact-id="numericContactId"
              :contact-record="contact"
              @summary="pendingCount = $event.total || 0"
            />
            <ContactAssetsTab
              v-else-if="activeTab === 'assets'"
              :contact-id="numericContactId"
            />
            <ContactContractsTab
              v-else-if="activeTab === 'contracts'"
              :contact-id="numericContactId"
            />
            <ContactEventsTab
              v-else-if="activeTab === 'events'"
              :contact-id="numericContactId"
            />
            <ContactSurveysTab
              v-else-if="activeTab === 'surveys'"
              :contact-id="numericContactId"
            />
            <ClientFilesPanel
              v-else-if="activeTab === 'files'"
              :contact-id="numericContactId"
            />
            <ContactNotes v-else :contact-id="numericContactId" />
          </div>
        </main>
      </div>
    </div>
  </div>
</template>
