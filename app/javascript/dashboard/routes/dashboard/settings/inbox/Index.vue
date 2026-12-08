<script setup>
import { useAlert } from 'dashboard/composables';
import Thumbnail from 'dashboard/components/widgets/Thumbnail.vue';
import { useAdmin } from 'dashboard/composables/useAdmin';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import TableFooter from 'dashboard/components/widgets/TableFooter.vue';
import { computed, ref, watch } from 'vue';
import { useI18n } from 'dashboard/composables/useI18n';
import { useStoreGetters, useStore } from 'dashboard/composables/store';
import ChannelName from './components/ChannelName.vue';
import InboxGroupsOrderModal from 'dashboard/components/layout/sidebarComponents/InboxGroupsOrderModal.vue';
import { useUISettings } from 'dashboard/composables/useUISettings';
import {
  INBOX_GROUPS,
  UI_SETTINGS_KEY,
  groupInboxes,
  groupOrderFromUISettings,
} from 'dashboard/helper/inboxGroups';
import { INBOX_TYPES } from 'shared/mixins/inboxMixin';

const getters = useStoreGetters();
const store = useStore();
const { t } = useI18n();
// Escalamiento de la bandeja (auto_assignment_config.escalation) o {}.
const escalationOf = inbox =>
  (inbox.auto_assignment_config && inbox.auto_assignment_config.escalation) ||
  {};
const { isAdmin } = useAdmin();

// feat/chat_interno_pulido — «Ordenar en el menú» (antes «Ordenar bandejas» en el menú de
// Conversaciones): el orden de los grupos de bandejas en el menú. Es de cada agente
// (uiSettings) y no incluye «Interno», que va aparte como «Chat interno».
const { uiSettings, updateUISettings } = useUISettings();
const showOrderModal = ref(false);
const accountId = computed(() => getters.getCurrentAccountId.value);
const customerInboxes = computed(() =>
  getters['inboxes/getInboxes'].value.filter(
    inbox => inbox.channel_type !== INBOX_TYPES.INTERNAL
  )
);
const menuGroupOrder = computed(() =>
  groupOrderFromUISettings(uiSettings.value, accountId.value).filter(
    key => key !== INBOX_GROUPS.INTERNAL
  )
);
const menuGroupCounts = computed(() =>
  Object.fromEntries(
    groupInboxes(customerInboxes.value, menuGroupOrder.value).map(group => [
      group.key,
      group.inboxes.length,
    ])
  )
);
const saveMenuGroupOrder = order => {
  const byAccount =
    (uiSettings.value && uiSettings.value[UI_SETTINGS_KEY]) || {};
  updateUISettings({
    [UI_SETTINGS_KEY]: { ...byAccount, [accountId.value]: order },
  });
  showOrderModal.value = false;
};

const showDeletePopup = ref(false);
const selectedInbox = ref({});

// Search & filter state
const searchQuery = ref('');
const selectedChannelType = ref('');
const currentPage = ref(1);
const PAGE_SIZE = 5;

// feat/chat_interno_pulido: «Interno» no se configura ni se borra aquí (no es una bandeja
// de clientes; borrarla quitaría el chat interno de la cuenta).
const inboxesList = computed(() => customerInboxes.value);
const uiFlags = computed(() => getters['inboxes/getUIFlags'].value);

// Channel type options for the filter dropdown
const channelTypeOptions = computed(() => [
  { value: '', label: t('INBOX_MGMT.ALL_CHANNELS') },
  { value: 'Channel::WebWidget', label: t('INBOX_MGMT.CHANNELS.WEB_WIDGET') },
  { value: 'Channel::Whatsapp', label: t('INBOX_MGMT.CHANNELS.WHATSAPP') },
  { value: 'Channel::Email', label: t('INBOX_MGMT.CHANNELS.EMAIL') },
  {
    value: 'Channel::FacebookPage',
    label: t('INBOX_MGMT.CHANNELS.MESSENGER'),
  },
  {
    value: 'Channel::Instagram',
    label: t('INBOX_MGMT.CHANNELS.INSTAGRAM'),
  },
  {
    value: 'Channel::TwilioSms',
    label: t('INBOX_MGMT.CHANNELS.TWILIO_SMS'),
  },
  { value: 'Channel::Telegram', label: t('INBOX_MGMT.CHANNELS.TELEGRAM') },
  { value: 'Channel::Line', label: t('INBOX_MGMT.CHANNELS.LINE') },
  { value: 'Channel::Tiktok', label: t('INBOX_MGMT.CHANNELS.TIKTOK') },
  { value: 'Channel::Api', label: t('INBOX_MGMT.CHANNELS.API') },
  { value: 'Channel::Sms', label: t('INBOX_MGMT.CHANNELS.SMS') },
]);

// Filtered inboxes based on search and channel type
const filteredInboxes = computed(() => {
  let result = inboxesList.value;

  if (searchQuery.value) {
    const query = searchQuery.value.toLowerCase();
    result = result.filter(inbox => inbox.name.toLowerCase().includes(query));
  }

  if (selectedChannelType.value) {
    result = result.filter(
      inbox => inbox.channel_type === selectedChannelType.value
    );
  }

  return result;
});

const totalCount = computed(() => filteredInboxes.value.length);

// Paginated subset of filtered inboxes
const paginatedInboxes = computed(() => {
  const start = (currentPage.value - 1) * PAGE_SIZE;
  return filteredInboxes.value.slice(start, start + PAGE_SIZE);
});

// Reset page when filters change
watch([searchQuery, selectedChannelType], () => {
  currentPage.value = 1;
});

const onPageChange = page => {
  currentPage.value = page;
};

const deleteConfirmText = computed(
  () => `${t('INBOX_MGMT.DELETE.CONFIRM.YES')} ${selectedInbox.value.name}`
);

const deleteRejectText = computed(
  () => `${t('INBOX_MGMT.DELETE.CONFIRM.NO')} ${selectedInbox.value.name}`
);

const confirmDeleteMessage = computed(
  () => `${t('INBOX_MGMT.DELETE.CONFIRM.MESSAGE')} ${selectedInbox.value.name}?`
);
const confirmPlaceHolderText = computed(
  () =>
    `${t('INBOX_MGMT.DELETE.CONFIRM.PLACE_HOLDER', {
      inboxName: selectedInbox.value.name,
    })}`
);

const deleteInbox = async ({ id }) => {
  try {
    await store.dispatch('inboxes/delete', id);
    useAlert(t('INBOX_MGMT.DELETE.API.SUCCESS_MESSAGE'));
  } catch (error) {
    useAlert(t('INBOX_MGMT.DELETE.API.ERROR_MESSAGE'));
  }
};
const closeDelete = () => {
  showDeletePopup.value = false;
  selectedInbox.value = {};
};

const confirmDeletion = () => {
  deleteInbox(selectedInbox.value);
  closeDelete();
};
const openDelete = inbox => {
  showDeletePopup.value = true;
  selectedInbox.value = inbox;
};
</script>

<template>
  <SettingsLayout
    :no-records-found="!inboxesList.length"
    :no-records-message="$t('INBOX_MGMT.LIST.404')"
    :is-loading="uiFlags.isFetching"
  >
    <template #header>
      <BaseSettingsHeader
        :title="$t('INBOX_MGMT.HEADER')"
        :description="$t('INBOX_MGMT.DESCRIPTION')"
        feature-name="inboxes"
      >
        <template #actions>
          <woot-button
            variant="smooth"
            color-scheme="secondary"
            icon="arrow-sort"
            @click="showOrderModal = true"
          >
            {{ $t('INBOX_MGMT.SORT_IN_MENU') }}
          </woot-button>
          <router-link
            v-if="isAdmin"
            class="button nice rounded-md"
            :to="{ name: 'settings_inbox_new' }"
          >
            <fluent-icon icon="add-circle" />
            {{ $t('SETTINGS.INBOXES.NEW_INBOX') }}
          </router-link>
        </template>
      </BaseSettingsHeader>
    </template>

    <template #preBody>
      <div v-if="inboxesList.length" class="flex items-center gap-3 mb-4">
        <div class="relative w-[70%]">
          <fluent-icon
            icon="search"
            class="absolute ltr:left-2 rtl:right-2 top-2.5 text-slate-400"
            size="14"
          />
          <input
            v-model="searchQuery"
            type="text"
            :placeholder="$t('INBOX_MGMT.SEARCH.PLACEHOLDER')"
            class="!mb-0 ltr:pl-8 rtl:pr-8 ltr:pr-3 rtl:pl-3 py-2 w-full border border-slate-200 dark:border-slate-600 rounded-md bg-white dark:bg-slate-800 text-sm text-slate-700 dark:text-slate-100 focus:outline-none focus:ring-1 focus:ring-woot-500"
          />
        </div>
        <select
          v-model="selectedChannelType"
          class="!mb-0 w-[30%] py-2 px-3 border border-slate-200 dark:border-slate-600 rounded-md bg-white dark:bg-slate-800 text-sm text-slate-700 dark:text-slate-100 focus:outline-none focus:ring-1 focus:ring-woot-500"
        >
          <option
            v-for="opt in channelTypeOptions"
            :key="opt.value"
            :value="opt.value"
          >
            {{ opt.label }}
          </option>
        </select>
      </div>
    </template>

    <template #body>
      <p
        v-if="!paginatedInboxes.length"
        class="flex items-center justify-center text-base text-slate-700 dark:text-slate-100 py-8"
      >
        {{ $t('INBOX_MGMT.SEARCH.NO_RESULTS') }}
      </p>
      <table
        v-else
        class="min-w-full overflow-x-auto divide-y divide-slate-75 dark:divide-slate-700"
      >
        <tbody
          class="divide-y divide-slate-25 dark:divide-slate-800 flex-1 text-slate-700 dark:text-slate-100"
        >
          <tr v-for="inbox in paginatedInboxes" :key="inbox.id">
            <td class="py-4 ltr:pr-4 rtl:pl-4">
              <div class="flex items-center flex-row gap-4">
                <Thumbnail
                  v-if="inbox.avatar_url"
                  class="bg-black-50 dark:bg-black-800 rounded-full p-2 ring ring-opacity-20 dark:ring-opacity-80 ring-black-100 dark:ring-black-900 border border-slate-100 dark:border-slate-700/50 shadow-sm"
                  :src="inbox.avatar_url"
                  :username="inbox.name"
                  size="48px"
                />
                <div
                  v-else
                  class="w-12 h-12 bg-black-50 dark:bg-black-800 rounded-full p-2 ring ring-opacity-20 dark:ring-opacity-80 ring-black-100 dark:ring-black-900 border border-slate-100 dark:border-slate-700/50 shadow-sm block"
                >
                  <svg
                    xmlns="http://www.w3.org/2000/svg"
                    width="32"
                    height="32"
                    viewBox="0 0 24 24"
                    class="opacity-80 p-1"
                  >
                    <path
                      fill="currentColor"
                      d="M1 12c0-5.185 0-7.778 1.61-9.39C4.223 1 6.816 1 12 1s7.778 0 9.39 1.61C23 4.223 23 6.816 23 12s0 7.778-1.61 9.39C19.777 23 17.184 23 12 23s-7.778 0-9.39-1.61C1 19.777 1 17.184 1 12"
                      opacity=".35"
                    />
                    <path
                      fill="currentColor"
                      d="M2.61 21.389c1.612 1.61 4.205 1.61 9.39 1.61s7.778 0 9.39-1.61c1.492-1.493 1.601-3.829 1.61-8.29h-3.476c-.996 0-1.494 0-1.931.202c-.438.201-.762.58-1.41 1.335l-.666.777c-.648.756-.972 1.134-1.41 1.335s-.935.202-1.93.202h-.353c-.996 0-1.494 0-1.931-.202c-.438-.2-.762-.579-1.41-1.335l-.666-.777c-.648-.756-.972-1.134-1.41-1.335s-.935-.201-1.93-.201H1c.008 4.46.118 6.796 1.61 8.289"
                    />
                  </svg>
                </div>
                <div>
                  <span class="block font-medium capitalize">
                    {{ inbox.name }}
                  </span>
                  <ChannelName
                    :channel-type="inbox.channel_type"
                    :medium="inbox.medium"
                  />
                  <!-- Escalamiento por bandeja (2026-12-08): de un vistazo qué canal está cubierto -->
                  <span
                    v-if="escalationOf(inbox).enabled"
                    class="inline-block mt-1 px-1.5 text-[11px] rounded bg-amber-50 text-amber-700 dark:bg-amber-900/30 dark:text-amber-300"
                    data-test="inbox-escalation-badge"
                  >
                    {{
                      t('INBOX_MGMT.ESCALATION.BADGE', {
                        one: escalationOf(inbox).level1_minutes,
                        two: escalationOf(inbox).level2_minutes,
                      })
                    }}
                  </span>
                </div>
              </div>
            </td>

            <td class="py-4">
              <div class="flex gap-1 justify-end">
                <router-link
                  :to="{
                    name: 'settings_inbox_show',
                    params: { inboxId: inbox.id },
                  }"
                >
                  <woot-button
                    v-if="isAdmin"
                    v-tooltip.top="$t('INBOX_MGMT.SETTINGS')"
                    variant="smooth"
                    size="tiny"
                    icon="settings"
                    color-scheme="secondary"
                    class-names="grey-btn"
                  />
                </router-link>

                <woot-button
                  v-if="isAdmin"
                  v-tooltip.top="$t('INBOX_MGMT.DELETE.BUTTON_TEXT')"
                  variant="smooth"
                  color-scheme="alert"
                  size="tiny"
                  class-names="grey-btn"
                  icon="dismiss-circle"
                  @click="openDelete(inbox)"
                />
              </div>
            </td>
          </tr>
        </tbody>
      </table>
      <TableFooter
        :current-page="currentPage"
        :total-count="totalCount"
        :page-size="PAGE_SIZE"
        @pageChange="onPageChange"
      />
    </template>

    <InboxGroupsOrderModal
      v-if="showOrderModal"
      :order="menuGroupOrder"
      :counts="menuGroupCounts"
      @close="showOrderModal = false"
      @save="saveMenuGroupOrder"
    />
    <woot-confirm-delete-modal
      v-if="showDeletePopup"
      :show.sync="showDeletePopup"
      :title="$t('INBOX_MGMT.DELETE.CONFIRM.TITLE')"
      :message="confirmDeleteMessage"
      :confirm-text="deleteConfirmText"
      :reject-text="deleteRejectText"
      :confirm-value="selectedInbox.name"
      :confirm-place-holder-text="confirmPlaceHolderText"
      @onConfirm="confirmDeletion"
      @onClose="closeDelete"
    />
  </SettingsLayout>
</template>
