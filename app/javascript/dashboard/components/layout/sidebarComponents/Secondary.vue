<script>
import { frontendURL } from '../../../helper/URLHelper';
import SecondaryNavItem from './SecondaryNavItem.vue';
import AccountContext from './AccountContext.vue';
import { mapGetters } from 'vuex';
import { FEATURE_FLAGS } from '../../../featureFlags';
import {
  getUserPermissions,
  hasPermissions,
} from '../../../helper/permissionsHelper';
import { routesWithPermissions } from '../../../routes';
import { useUISettings } from 'dashboard/composables/useUISettings';
import {
  groupInboxes,
  groupOrderFromUISettings,
  inboxGroupFor,
  resolveOpenGroup,
  toggleOpenGroup,
} from 'dashboard/helper/inboxGroups'; // feat/bandejas_por_tipo
import { INBOX_TYPES } from 'shared/mixins/inboxMixin';
import {
  canDispatch,
  canSeeArea,
  getUserAccess,
  seesAllBudget,
  seesOwnBudget,
  distributorBlocked,
} from 'dashboard/helper/accessHelper';

// Ítems con `accessCheck`: permisos que no son un área completa.
const ACCESS_CHECKS = {
  dispatch: canDispatch,
  budgetAll: seesAllBudget,
  budgetOwn: seesOwnBudget,
};

export default {
  components: {
    AccountContext,
    SecondaryNavItem,
  },
  props: {
    accountId: {
      type: Number,
      default: 0,
    },
    labels: {
      type: Array,
      default: () => [],
    },
    inboxes: {
      type: Array,
      default: () => [],
    },
    teams: {
      type: Array,
      default: () => [],
    },
    customViews: {
      type: Array,
      default: () => [],
    },
    // Nueva prop para tipos de proceso kanban
    kanbanTypes: {
      type: Array,
      default: () => [],
    },
    menuConfig: {
      type: Object,
      default: () => {},
    },
    currentUser: {
      type: Object,
      default: () => {},
    },
    isOnChatwootCloud: {
      type: Boolean,
      default: false,
    },
  },
  setup() {
    const { uiSettings } = useUISettings();
    return { uiSettings };
  },
  data() {
    // Acordeón del menú secundario: `toState` del único grupo colapsable
    // abierto (null = todos plegados).
    return {
      // Grupos plegables abiertos (varios a la vez).
      openGroup: [],
      caseSettingsRequested: false, // @tickets_cases
      // Grupo de bandejas abierto (acordeón): '' = aún no elige → el primero;
      // null = todos cerrados.
      openInboxGroup: '',
    };
  },
  // @tickets_cases — los ítems con `visibleGetter` dependen de la configuración
  // del módulo de casos: se pide una vez cuando el menú los trae.
  watch: {
    // feat/bandejas_por_tipo: al entrar a una bandeja se abre su grupo.
    // (también cuando las bandejas terminan de cargar después de la ruta).
    '$route.params.inbox_id': {
      immediate: true,
      handler: 'openGroupOfCurrentInbox',
    },
    inboxes: 'openGroupOfCurrentInbox',
    // Menú v2: al estar en una pantalla de un grupo plegable, el grupo se abre. En una que no es de ningún
    // grupo (Catálogos › Productos y servicios, arriba) se abre el grupo marcado defaultOpen (Ventas).
    '$route.name': {
      immediate: true,
      handler(name) {
        const items = (this.menuConfig && this.menuConfig.menuItems) || [];
        const group =
          items.find(
            item =>
              item.collapsible &&
              (item.children || []).some(child => child.toStateName === name)
          ) || items.find(item => item.collapsible && item.defaultOpen);
        if (group && !this.openGroup.includes(group.toState))
          this.openGroup = [...this.openGroup, group.toState];
      },
    },
    menuConfig: {
      immediate: true,
      handler(config) {
        const needsSettings = ((config && config.menuItems) || []).some(
          item =>
            item.visibleGetter ||
            (item.children || []).some(child => child.visibleGetter)
        );
        if (needsSettings && !this.caseSettingsRequested) {
          this.caseSettingsRequested = true;
          this.$store.dispatch('caseTickets/fetchSettings').catch(() => {});
        }
      },
    },
  },
  computed: {
    ...mapGetters({
      isFeatureEnabledonAccount: 'accounts/isFeatureEnabledonAccount',
      currentRole: 'getCurrentRole',
      internalChatUnread: 'internalChat/getUnread',
      notificationMetadata: 'notifications/getMeta',
    }),
    // feat/chat_interno_pulido: «Interno» no es una bandeja de clientes; va como
    // «Chat interno» arriba del menú (con lo que el agente tiene sin leer) y no
    // dentro de «Bandejas de entrada».
    customerInboxes() {
      return this.inboxes.filter(
        inbox => inbox.channel_type !== INBOX_TYPES.INTERNAL
      );
    },
    internalChatItem() {
      const inbox = this.inboxes.find(
        item => item.channel_type === INBOX_TYPES.INTERNAL
      );
      if (!inbox) return null;
      return {
        key: 'internal_chat',
        label: 'INTERNAL_CHAT',
        icon: 'chat-multiple',
        toState: frontendURL(`accounts/${this.accountId}/inbox/${inbox.id}`),
        count: this.internalChatUnread || undefined,
      };
    },
    isHomeMenu() {
      return !!this.menuConfig && this.menuConfig.parentNav === 'inicio';
    },
    hasSecondaryMenu() {
      return this.menuConfig.menuItems && this.menuConfig.menuItems.length;
    },
    contactCustomViews() {
      return this.customViews.filter(view => view.filter_type === 'contact');
    },
    accessibleMenuItems() {
      if (!this.currentRole) {
        return [];
      }
      // Catálogos en grupos (2026-12-02): cada opción del grupo pasa por el mismo filtro
      // (permiso, área, capacidad…) y el grupo sin opciones no sale.
      return this.menuConfig.menuItems
        .map(item => {
          if (!item.childrenByAccess) return item;
          const children = (item.children || []).filter(
            child =>
              (!child.featureFlag ||
                this.isFeatureEnabledonAccount(
                  this.accountId,
                  child.featureFlag
                )) &&
              this.isMenuItemAccessible(child)
          );
          return children.length ? { ...item, children } : null;
        })
        .filter(
          item =>
            item && (item.childrenByAccess || this.isMenuItemAccessible(item))
        )
        .map(item =>
          // Inicio › Notificaciones: los avisos sin leer (solo si hay).
          item.showUnreadNotifications && this.notificationMetadata.unreadCount
            ? { ...item, count: this.notificationMetadata.unreadCount }
            : item
        );
    },

    hideAllInboxForAgents() {
      return (
        this.isFeatureEnabledonAccount(
          this.accountId,
          'hide_all_inbox_for_agent'
        ) && this.currentRole !== 'administrator'
      );
    },

    // feat/bandejas_por_tipo — en vez de una sola carpeta «Bandejas de entrada», un
    // grupo por tipo de canal en el orden que eligió el agente (helper/inboxGroups.js).
    inboxGroupOrder() {
      return groupOrderFromUISettings(this.uiSettings, this.accountId);
    },
    inboxGroups() {
      return groupInboxes(this.customerInboxes, this.inboxGroupOrder);
    },
    effectiveOpenInboxGroup() {
      return resolveOpenGroup(this.openInboxGroup, this.inboxGroups);
    },
    canSeeInboxes() {
      return !(
        this.hideAllInboxForAgents && this.currentRole !== 'administrator'
      );
    },
    inboxSections() {
      if (!this.canSeeInboxes) return [];
      const base = {
        icon: 'folder',
        hasSubMenu: true,
        toState: frontendURL(`accounts/${this.accountId}/settings/inboxes/new`),
        toStateName: 'settings_inbox_new',
        newLinkTag: 'NEW_INBOX',
        newLinkRouteName: 'settings_inbox_new',
      };
      // Sin bandejas queda la carpeta de siempre, para no perder «Nueva bandeja».
      if (!this.inboxGroups.length) {
        return [
          {
            ...base,
            label: 'INBOXES',
            key: 'inbox',
            newLink: this.showNewLink(FEATURE_FLAGS.INBOX_MANAGEMENT),
            children: [],
          },
        ];
      }
      const last = this.inboxGroups.length - 1;
      // Título «Bandejas de entrada» arriba de los grupos (solo texto, no se pliega).
      const heading = {
        icon: 'folder',
        label: 'INBOXES',
        key: 'inbox_heading',
        children: [],
      };
      const groups = this.inboxGroups.map((group, index) => ({
        ...base,
        nested: true,
        label: `INBOX_GROUPS.${group.key.toUpperCase()}`,
        key: `inbox_group_${group.key}`,
        foldKey: group.key,
        folded: group.key !== this.effectiveOpenInboxGroup,
        labelCount: group.inboxes.length,
        // «Nueva bandeja» una sola vez, al final del último grupo.
        newLink:
          index === last && this.showNewLink(FEATURE_FLAGS.INBOX_MANAGEMENT),
        children: group.inboxes.map(inbox => ({
          id: inbox.id,
          label: inbox.name,
          truncateLabel: true,
          toState: frontendURL(`accounts/${this.accountId}/inbox/${inbox.id}`),
          type: inbox.channel_type,
          phoneNumber: inbox.phone_number,
          reauthorizationRequired: inbox.reauthorization_required,
        })),
      }));
      return [heading, ...groups];
    },
    labelSection() {
      return {
        icon: 'number-symbol',
        label: 'LABELS',
        hasSubMenu: true,
        newLink: this.showNewLink(FEATURE_FLAGS.TEAM_MANAGEMENT),
        newLinkTag: 'NEW_LABEL',
        key: 'label',
        toState: frontendURL(`accounts/${this.accountId}/settings/labels`),
        toStateName: 'labels_list',
        showModalForNewItem: true,
        modalName: 'AddLabel',
        dataTestid: 'sidebar-new-label-button',
        childLimit: 10, // «Mostrar más» después de las primeras 10
        children: this.labels.map(label => ({
          id: label.id,
          label: label.title,
          color: label.color,
          truncateLabel: true,
          toState: frontendURL(
            `accounts/${this.accountId}/label/${label.title}`
          ),
        })),
      };
    },

    contactLabelSection() {
      return {
        icon: 'number-symbol',
        label: 'TAGGED_WITH',
        hasSubMenu: true,
        childLimit: 10, // «Mostrar más» después de las primeras 10
        key: 'label',
        newLink: this.showNewLink(FEATURE_FLAGS.TEAM_MANAGEMENT),
        newLinkTag: 'NEW_LABEL',
        toState: frontendURL(`accounts/${this.accountId}/settings/labels`),
        toStateName: 'labels_list',
        showModalForNewItem: true,
        modalName: 'AddLabel',
        children: this.labels.map(label => ({
          id: label.id,
          label: label.title,
          color: label.color,
          truncateLabel: true,
          toState: frontendURL(
            `accounts/${this.accountId}/labels/${label.title}/contacts`
          ),
        })),
      };
    },

    // KANBAN0725 - inicio
    kanbanLabelSection() {
      return {
        icon: 'number-symbol',
        label: 'LABELS',
        hasSubMenu: true,
        key: 'kanban_label',
        newLink: this.showNewLink(FEATURE_FLAGS.TEAM_MANAGEMENT),
        newLinkTag: 'NEW_LABEL',
        toState: frontendURL(`accounts/${this.accountId}/settings/labels`),
        toStateName: 'labels_list',
        showModalForNewItem: true,
        modalName: 'AddLabel',
        dataTestid: 'sidebar-kanban-new-label-button',
        children: this.labels.map(label => ({
          id: label.id,
          label: label.title,
          color: label.color,
          truncateLabel: true,
          toState: frontendURL(
            `accounts/${this.accountId}/kanban/label/${label.title}`
          ),
        })),
      };
    },
    // KANBAN0725 - fin

    // KANBAN0725 - INI para los estados
    kanbanStatesSection() {
      return {
        icon: 'workflow', // o 'status' o 'clipboard-flow'
        label: 'ESTADOS', // o 'KANBAN_STATES'
        hasSubMenu: true,
        key: 'kanban_states',
        // No necesita newLink ya que los estados son fijos
        children: [
          {
            id: 'open',
            label: 'AQUI CONTACTO INICIAL',
            color: '#3b82f6', // Azul para contacto inicial
            truncateLabel: false,
            toState: frontendURL(
              `accounts/${this.accountId}/kanban/status/open`
            ),
          },
          {
            id: 'pending',
            label: 'NECESIDADES',
            color: '#f59e0b', // Amarillo para en progreso
            truncateLabel: false,
            toState: frontendURL(
              `accounts/${this.accountId}/kanban/status/pending`
            ),
          },
          {
            id: 'resolved',
            label: 'CIERRE',
            color: '#10b981', // Verde para completado
            truncateLabel: false,
            toState: frontendURL(
              `accounts/${this.accountId}/kanban/status/resolved`
            ),
          },
          {
            id: 'helpme',
            label: 'POSTVENTA',
            color: '#8b5cf6', // Púrpura para postventa
            truncateLabel: false,
            toState: frontendURL(
              `accounts/${this.accountId}/kanban/status/snoozed`
            ),
          },
        ],
      };
    },
    // KANBAN0725 -FIN para los estados

    // Nueva sección para tipos de proceso kanban
    kanbanTypesSection() {
      return {
        icon: 'clipboard-list', // Icono para tipos de proceso
        label: 'TIPO_DE_PROCESO',
        hasSubMenu: true,
        key: 'kanban_types',
        newLink: this.showNewLink(FEATURE_FLAGS.TEAM_MANAGEMENT),
        newLinkTag: 'NEW_KANBAN_TYPE',
        // toState: frontendURL(`accounts/${this.accountId}/settings/kanban`),
        toState: frontendURL(`accounts/${this.accountId}/settings/kanban`),
        toStateName: 'kanban_types_list',
        showModalForNewItem: true,
        modalName: 'AddKanbanType',
        dataTestid: 'sidebar-kanban-new-type-button',
        children: this.kanbanTypes.map(kanbanType => ({
          id: kanbanType.id,
          label: kanbanType.name,
          color: kanbanType.color || '#3b82f6',
          truncateLabel: true,
          toState: frontendURL(
            `accounts/${this.accountId}/kanban/type/${kanbanType.id}`
          ),
        })),
      };
    },

    teamSection() {
      return {
        icon: 'people-team',
        label: 'TEAMS',
        hasSubMenu: true,
        // Sin «+ Nuevo equipo»: los equipos se crean en Ajustes › Equipos.
        newLink: false,
        newLinkTag: 'NEW_TEAM',
        key: 'team',
        toState: frontendURL(`accounts/${this.accountId}/settings/teams/new`),
        toStateName: 'settings_teams_new',
        newLinkRouteName: 'settings_teams_new',
        children: this.teams.map(team => ({
          id: team.id,
          label: team.name,
          truncateLabel: true,
          toState: frontendURL(`accounts/${this.accountId}/team/${team.id}`),
        })),
      };
    },

    foldersSection() {
      return {
        icon: 'folder',
        label: 'CUSTOM_VIEWS_FOLDER',
        hasSubMenu: true,
        key: 'custom_view',
        children: this.customViews
          .filter(view => view.filter_type === 'conversation')
          .map(view => ({
            id: view.id,
            label: view.name,
            truncateLabel: true,
            toState: frontendURL(
              `accounts/${this.accountId}/custom_view/${view.id}`
            ),
          })),
      };
    },

    contactSegmentsSection() {
      return {
        icon: 'folder',
        label: 'CUSTOM_VIEWS_SEGMENTS',
        hasSubMenu: true,
        key: 'custom_view',
        children: this.customViews
          .filter(view => view.filter_type === 'contact')
          .map(view => ({
            id: view.id,
            label: view.name,
            truncateLabel: true,
            toState: frontendURL(
              `accounts/${this.accountId}/contacts/custom_view/${view.id}`
            ),
          })),
      };
    },

    additionalSecondaryMenuItems() {
      let conversationMenuItems = [...this.inboxSections, this.labelSection];
      let contactMenuItems = [this.contactLabelSection];

      // KANBAN0725 - INI - Agregando tipos de proceso a kanban
      let kanbanMenuItems = [
        // this.kanbanStatesSection,
        this.kanbanTypesSection, // Nueva sección para tipos de proceso
        // this.kanbanLabelSection
      ];
      // KANBAN0725 - FIN

      if (this.teams.length) {
        conversationMenuItems = [this.teamSection, ...conversationMenuItems];
      }
      if (this.customViews.length) {
        conversationMenuItems = [this.foldersSection, ...conversationMenuItems];
      }
      if (this.contactCustomViews.length) {
        contactMenuItems = [this.contactSegmentsSection, ...contactMenuItems];
      }

      // feat/chat_interno_pulido: «Ordenar bandejas» se fue a Ajustes › Bandejas de entrada
      // («Ordenar en el menú»).
      // feat/chat_interno_pulido: «Chat interno» antes de todo lo demás.
      if (this.internalChatItem) {
        conversationMenuItems = [
          this.internalChatItem,
          ...conversationMenuItems,
        ];
      }
      return {
        conversations: conversationMenuItems,
        contacts: contactMenuItems,
        kanban: kanbanMenuItems,
      };
    },
  },
  methods: {
    // Si la persona puede ver esta opción del menú (permiso de la ruta, nube, área,
    // permiso suelto, capacidad y lo que decide el backend).
    isMenuItemAccessible(item) {
      const userPermissions = getUserPermissions(
        this.currentUser,
        this.accountId
      );
      if (
        !hasPermissions(
          routesWithPermissions[item.toStateName],
          userPermissions
        )
      ) {
        return false;
      }
      if (item.showOnlyOnCloud) {
        return this.isOnChatwootCloud;
      }
      // Ítem de otra área (p. ej. Inicio › Reportes es de Agenda): solo si el rol la ve.
      if (
        item.area &&
        !canSeeArea(getUserAccess(this.currentUser, this.accountId), item.area)
      ) {
        return false;
      }
      // Distribuidor: lo que no abre no sale en el menú.
      if (
        distributorBlocked(
          getUserAccess(this.currentUser, this.accountId),
          item.toStateName
        )
      )
        return false;
      // Permiso que no es un área completa (p. ej. Despacho).
      if (
        item.accessCheck &&
        !ACCESS_CHECKS[item.accessCheck](
          getUserAccess(this.currentUser, this.accountId)
        )
      ) {
        return false;
      }
      // Plan-Organizador-Sectores — la capacidad apagada en Ajustes › Tu empresa no sale.
      if (
        item.capability &&
        !this.$store.getters['accounts/hasCapability'](
          this.accountId,
          item.capability
        )
      ) {
        return false;
      }
      // @tickets_cases — permiso que decide el backend (p. ej. «Resumen del negocio»).
      if (item.visibleGetter) {
        return this.$store.getters[item.visibleGetter];
      }
      return true;
    },
    // Acordeón: abrir uno cierra los demás; volver a tocar el abierto lo cierra.
    onFoldInboxGroup(key) {
      this.openInboxGroup = toggleOpenGroup(this.effectiveOpenInboxGroup, key);
    },
    openGroupOfCurrentInbox() {
      const inboxId = Number(this.$route.params.inbox_id);
      const inbox = inboxId && this.inboxes.find(item => item.id === inboxId);
      if (inbox) this.openInboxGroup = inboxGroupFor(inbox);
    },
    onToggleGroup(groupId) {
      if (!groupId) return;
      this.openGroup = this.openGroup.includes(groupId)
        ? this.openGroup.filter(id => id !== groupId)
        : [...this.openGroup, groupId];
    },
    showAddLabelPopup() {
      this.$emit('addLabel');
    },
    // Nuevo método para tipos de proceso kanban
    showAddKanbanTypePopup() {
      this.$emit('addKanbanType');
    },

    toggleAccountModal() {
      this.$emit('toggleAccounts');
    },
    showNewLink(featureFlag) {
      return this.isFeatureEnabledonAccount(this.accountId, featureFlag);
    },
  },
};
</script>

<template>
  <div
    v-if="hasSecondaryMenu"
    class="flex flex-col h-full px-2 pb-8 overflow-auto text-sm bg-white border-r w-48 dark:bg-slate-900 dark:border-slate-800/50 rtl:border-r-0 rtl:border-l border-slate-50"
  >
    <!-- Cambiar de cuenta: solo en el menú de Inicio (se usa poco; también está en el
         menú de la foto, abajo). En los demás menús la lista empieza directo. -->
    <div v-if="isHomeMenu" class="flex items-center justify-between pt-2 mb-2">
      <AccountContext @toggleAccounts="toggleAccountModal" />
    </div>
    <div v-else class="pt-2" />

    <!-- Menú items -->
    <transition-group name="menu-list" tag="ul" class="mb-0 ml-0 list-none">
      <SecondaryNavItem
        v-for="menuItem in accessibleMenuItems"
        :key="menuItem.toState"
        :menu-item="menuItem"
        :open-group="openGroup"
        @toggleGroup="onToggleGroup"
      />
      <SecondaryNavItem
        v-for="menuItem in additionalSecondaryMenuItems[
          menuConfig.extraSections || menuConfig.parentNav
        ]"
        :key="menuItem.key"
        :menu-item="menuItem"
        :open-group="openGroup"
        @toggleGroup="onToggleGroup"
        @addLabel="showAddLabelPopup"
        @addKanbanType="showAddKanbanTypePopup"
        @fold="onFoldInboxGroup"
      />
    </transition-group>
  </div>
</template>
