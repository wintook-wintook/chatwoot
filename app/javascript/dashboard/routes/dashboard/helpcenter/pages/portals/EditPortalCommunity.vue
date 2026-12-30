<script setup>
// Centro de ayuda · Comunidad (docs/centro_ayuda_comunidad_plan.md F0): lo que el portal prende. Todo viene apagado.
// En pestañas (docs/soporte_eficiente_plan.md E1): Comentarios · Chat · Casos · Investigar · Límites; las tres últimas, con el chat prendido.
// Investigar, solo en el portal de Dali (docs/dali_investiga_en_la_platica_plan.md I4).
import SettingsLayout from 'dashboard/routes/dashboard/helpcenter/components/Layout/SettingsLayout.vue';
import { useAlert } from 'dashboard/composables';
import { useStoreGetters, useStore } from 'dashboard/composables/store';
import { useRoute } from 'dashboard/composables/route';
import { useI18n } from 'dashboard/composables/useI18n';
import { frontendURL } from 'dashboard/helper/URLHelper';
import CaseTypesAPI from 'dashboard/api/caseTypes';
import { computed, onMounted, reactive, ref, watch } from 'vue';

const getters = useStoreGetters();
const store = useStore();
const route = useRoute();
const { t } = useI18n();

const uiFlags = getters['portals/uiFlagsIn'];
const portal = computed(() =>
  getters['portals/portalBySlug'].value(route.params.portalSlug)
);
const chatAvailable = computed(() =>
  Boolean(portal.value && portal.value.community_chat_available)
);
const isDaliPortal = computed(() =>
  Boolean(portal.value && portal.value.dali_portal)
);
// Las bandejas donde contesta Dali Soporte (docs/dali_soporte_canales_plan.md C4); se activa en cada bandeja.
const daliChannels = computed(
  () => (portal.value && portal.value.dali_channels) || []
);
const inboxUrl = inbox =>
  frontendURL(
    `accounts/${route.params.accountId}/settings/inboxes/${inbox.id}`
  );

const ticketsAvailable = computed(() =>
  Boolean(portal.value && portal.value.tickets_available)
);

const MODERATIONS = ['before', 'after'];
// Caso al acabarse los intentos del chat (docs/centro_ayuda_casos_plan.md F0).
const CASE_MODES = ['internal', 'customer'];
const CASE_PRIORITIES = ['low', 'medium', 'high', 'urgent'];
const CASE_DEFAULTS = {
  enabled: false,
  case_type_id: null,
  mode: 'internal',
  requester_id: null,
  assignee_id: null,
  team_id: null,
  fault_team_id: null,
  priority: 'medium',
};
// Investigar a fondo: apagado de fábrica. no_cause: qué hacer si no confirma la causa.
const NO_CAUSE = ['raise', 'ask'];
const DEEP_REVIEW_DEFAULTS = { enabled: false, no_cause: 'raise' };
// Topes del chat (mismos rangos que PortalCommunity::LIMITS). Fuera de rango, el servidor los ajusta.
const LIMITS = {
  questions_per_visitor: { default: 20, min: 1, max: 500 },
  questions_per_portal: { default: 300, min: 1, max: 20000 },
  max_question: { default: 500, min: 100, max: 2000 },
  cases_per_visitor: { default: 5, min: 1, max: 50 },
  questions_per_guest: { default: 10, min: 1, max: 100 },
};
const LIMIT_DEFAULTS = Object.fromEntries(
  Object.entries(LIMITS).map(([name, limit]) => [name, limit.default])
);
const caseTypes = ref([]);
const agents = getters['agents/getAgents'];
const teams = getters['teams/getTeams'];
// Con qué nombre contesta el chat (PortalCommunity::AgentName).
const AGENT_NAME = 'Dali Soporte';
const AGENT_NAME_MAX = 40;
const RETRY_OPTIONS = [0, 1, 2, 3];
const form = reactive({
  comments: false,
  chat: false,
  dali_learns: false,
  moderation: 'before',
  chat_retries: 1,
  agent_name: AGENT_NAME,
  case: { ...CASE_DEFAULTS },
  limits: { ...LIMIT_DEFAULTS },
  deep_review: { ...DEEP_REVIEW_DEFAULTS },
});

function retryLabel(n) {
  if (n === 0) return t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_RETRIES.NONE');
  if (n === 1) return t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_RETRIES.ONE');
  return t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_RETRIES.TIMES', { n });
}

function load() {
  const community = (portal.value && portal.value.community) || {};
  form.comments = community.comments === true;
  form.chat = community.chat === true;
  form.dali_learns = community.dali_learns === true;
  form.moderation = community.moderation || 'before';
  form.chat_retries = Number.isInteger(community.chat_retries)
    ? community.chat_retries
    : 1;
  form.agent_name = community.agent_name || AGENT_NAME;
  form.case = { ...CASE_DEFAULTS, ...(community.case || {}) };
  form.limits = { ...LIMIT_DEFAULTS, ...(community.limits || {}) };
  form.deep_review = {
    ...DEEP_REVIEW_DEFAULTS,
    ...(community.deep_review || {}),
  };
}
watch(portal, load, { immediate: true });

onMounted(async () => {
  store.dispatch('agents/get');
  store.dispatch('teams/get');
  try {
    const { data } = await CaseTypesAPI.getAll();
    caseTypes.value = (data.case_types || []).filter(type => !type.retired);
  } catch (e) {
    caseTypes.value = [];
  }
});

const caseLocked = computed(
  () => !ticketsAvailable.value && !form.case.enabled
);
const caseModes = computed(() =>
  isDaliPortal.value ? ['internal'] : CASE_MODES
);
// El tope de casos solo se ve con el caso prendido; el de quien no se vinculó, solo en Dali (es el que contesta por canales).
const visibleLimits = computed(() =>
  Object.entries(LIMITS)
    .filter(([name]) => name !== 'cases_per_visitor' || form.case.enabled)
    .filter(([name]) => name !== 'questions_per_guest' || isDaliPortal.value)
    .map(([name, limit]) => ({ name, ...limit }))
);
const caseIncomplete = computed(
  () =>
    form.chat &&
    form.case.enabled &&
    (!form.case.case_type_id ||
      (form.case.mode === 'internal' && !form.case.requester_id))
);

const chatLocked = computed(() => !chatAvailable.value && !form.chat);

const tab = ref('forum');
const tabs = computed(() =>
  [
    'forum',
    'chat',
    ...(form.chat ? ['cases'] : []),
    ...(form.chat && isDaliPortal.value ? ['investigate'] : []),
    ...(form.chat ? ['limits'] : []),
  ].map(key => ({
    key,
    name: t(`HELP_CENTER.PORTAL.EDIT.COMMUNITY.TABS.${key}`),
  }))
);
const tabIndex = computed(() =>
  tabs.value.findIndex(item => item.key === tab.value)
);
function changeTab(index) {
  tab.value = tabs.value[index].key;
}
const shownAgentName = computed(() => form.agent_name.trim() || AGENT_NAME);

async function save() {
  if (caseIncomplete.value) {
    tab.value = 'cases';
    useAlert(t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.MISSING'));
    return;
  }
  try {
    await store.dispatch('portals/update', {
      portalSlug: route.params.portalSlug,
      config: {
        community: {
          comments: form.comments,
          chat: form.chat,
          dali_learns: isDaliPortal.value && form.dali_learns,
          moderation: form.moderation,
          chat_retries: form.chat_retries,
          agent_name: form.agent_name,
          case: {
            ...form.case,
            mode: isDaliPortal.value ? 'internal' : form.case.mode,
          },
          limits: { ...form.limits },
          deep_review: { ...form.deep_review },
        },
      },
    });
    useAlert(t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.SAVED'));
  } catch (error) {
    useAlert(error?.message || t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.ERROR'));
  }
}
</script>

<template>
  <SettingsLayout :title="$t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.TITLE')">
    <p class="mb-4 text-sm text-slate-600 dark:text-slate-300">
      {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.INTRO') }}
    </p>

    <woot-tabs v-if="portal" :index="tabIndex" class="mb-4" @change="changeTab">
      <woot-tabs-item
        v-for="item in tabs"
        :key="item.key"
        :name="item.name"
        :show-badge="false"
      />
    </woot-tabs>

    <div v-if="portal" class="mb-4">
      <div v-if="tab === 'forum'" class="flex flex-col gap-4">
        <label class="flex items-start gap-2 mb-0">
          <input
            v-model="form.comments"
            type="checkbox"
            class="mt-1"
            data-test="community-comments"
          />
          <span>
            <span class="block text-sm font-medium">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.COMMENTS.LABEL') }}
            </span>
            <span class="block text-xs text-slate-600 dark:text-slate-400">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.COMMENTS.HELP') }}
            </span>
          </span>
        </label>

        <div v-if="form.comments" class="flex flex-col gap-1 ml-6">
          <span class="text-sm font-medium">
            {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.MODERATION.LABEL') }}
          </span>
          <label
            v-for="mode in MODERATIONS"
            :key="mode"
            class="flex items-center gap-2 mb-0 text-sm"
          >
            <input
              v-model="form.moderation"
              type="radio"
              :value="mode"
              :data-test="`community-moderation-${mode}`"
            />
            {{ $t(`HELP_CENTER.PORTAL.EDIT.COMMUNITY.MODERATION.${mode}`) }}
          </label>
        </div>

        <label v-if="isDaliPortal" class="flex items-start gap-2 mb-0">
          <input
            v-model="form.dali_learns"
            type="checkbox"
            class="mt-1"
            data-test="community-dali-learns"
          />
          <span>
            <span class="block text-sm font-medium">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.DALI_LEARNS.LABEL') }}
            </span>
            <span class="block text-xs text-slate-600 dark:text-slate-400">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.DALI_LEARNS.HELP') }}
            </span>
          </span>
        </label>
      </div>

      <div v-else-if="tab === 'chat'" class="flex flex-wrap items-start gap-8">
        <div class="flex flex-col flex-1 gap-4 min-w-[20rem]">
          <label class="flex items-start gap-2 mb-0">
            <input
              v-model="form.chat"
              type="checkbox"
              class="mt-1"
              :disabled="chatLocked"
              data-test="community-chat"
            />
            <span>
              <span class="block text-sm font-medium">
                {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT.LABEL') }}
              </span>
              <span class="block text-xs text-slate-600 dark:text-slate-400">
                {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT.HELP') }}
              </span>
              <span
                v-if="!chatAvailable"
                class="block text-xs text-red-600 dark:text-red-400"
              >
                {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT.NEEDS_OPENAI') }}
              </span>
            </span>
          </label>

          <div v-if="form.chat" class="flex flex-col gap-1 ml-6">
            <label for="community-agent-name" class="mb-0 text-sm font-medium">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.AGENT_NAME.LABEL') }}
            </label>
            <input
              id="community-agent-name"
              v-model="form.agent_name"
              type="text"
              :maxlength="AGENT_NAME_MAX"
              :placeholder="AGENT_NAME"
              class="w-64 mb-0"
              data-test="community-agent-name"
            />
            <span class="text-xs text-slate-600 dark:text-slate-400">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.AGENT_NAME.HELP') }}
            </span>
          </div>
          <div
            v-if="form.chat && isDaliPortal"
            class="flex flex-col gap-1 ml-6"
            data-test="community-channels"
          >
            <span class="text-sm font-medium">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHANNELS.LABEL') }}
            </span>
            <span v-if="!daliChannels.length" class="text-sm">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHANNELS.NONE') }}
            </span>
            <router-link
              v-for="inbox in daliChannels"
              :key="inbox.id"
              :to="inboxUrl(inbox)"
              class="text-sm text-woot-600 hover:underline"
            >
              {{ inbox.name }} · {{ inbox.channel }}
            </router-link>
            <span class="text-xs text-slate-600 dark:text-slate-400">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHANNELS.HELP') }}
            </span>
          </div>
          <div v-if="form.chat" class="flex flex-col gap-1 ml-6">
            <label
              for="community-chat-retries"
              class="mb-0 text-sm font-medium"
            >
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_RETRIES.LABEL') }}
            </label>
            <select
              id="community-chat-retries"
              v-model.number="form.chat_retries"
              class="w-48 mb-0"
              data-test="community-chat-retries"
            >
              <option v-for="n in RETRY_OPTIONS" :key="n" :value="n">
                {{ retryLabel(n) }}
              </option>
            </select>
            <span class="text-xs text-slate-600 dark:text-slate-400">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_RETRIES.HELP') }}
            </span>
          </div>
        </div>
        <div
          v-if="form.chat"
          class="flex flex-col flex-shrink-0 w-72 gap-3 p-4 text-sm border border-solid rounded-lg border-slate-100 dark:border-slate-700"
          data-test="community-chat-preview"
        >
          <span class="text-xs text-slate-600 dark:text-slate-400">
            {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.PREVIEW.TITLE') }}
          </span>
          <div class="flex flex-col items-end">
            <span class="mb-1 text-xs font-medium">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.PREVIEW.PERSON') }}
            </span>
            <span class="px-3 py-2 rounded-lg bg-slate-50 dark:bg-slate-700">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.PREVIEW.QUESTION') }}
            </span>
          </div>
          <div class="flex flex-col">
            <span
              class="mb-1 text-xs font-medium break-words"
              data-test="community-preview-name"
            >
              {{ shownAgentName }}
            </span>
            <span>
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.PREVIEW.ANSWER') }}
            </span>
          </div>
        </div>
      </div>

      <div v-else-if="tab === 'cases'" class="flex flex-col gap-3">
        <label class="flex items-start gap-2 mb-0">
          <input
            v-model="form.case.enabled"
            type="checkbox"
            class="mt-1"
            :disabled="caseLocked"
            data-test="community-case"
          />
          <span>
            <span class="block text-sm font-medium">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.LABEL') }}
            </span>
            <span class="block text-xs text-slate-600 dark:text-slate-400">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.HELP') }}
            </span>
            <span
              v-if="!ticketsAvailable"
              class="block text-xs text-red-600 dark:text-red-400"
            >
              {{
                $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.NEEDS_TICKETS')
              }}
            </span>
          </span>
        </label>

        <div
          v-if="form.case.enabled"
          class="grid grid-cols-[10rem_16rem] items-center gap-x-3 gap-y-2 ml-6 text-sm"
        >
          <label for="community-case-type" class="mb-0 font-medium">
            {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.TYPE') }}
          </label>
          <select
            id="community-case-type"
            v-model.number="form.case.case_type_id"
            class="mb-0"
            data-test="community-case-type"
          >
            <option :value="null" disabled>
              {{
                $t(
                  'HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.TYPE_PLACEHOLDER'
                )
              }}
            </option>
            <option v-for="type in caseTypes" :key="type.id" :value="type.id">
              {{ type.name }}
            </option>
          </select>

          <span class="font-medium">
            {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.MODE') }}
          </span>
          <div class="flex flex-col gap-1">
            <label
              v-for="mode in caseModes"
              :key="mode"
              class="flex items-center gap-2 mb-0"
            >
              <input
                v-model="form.case.mode"
                type="radio"
                :value="mode"
                :data-test="`community-case-mode-${mode}`"
              />
              {{
                $t(`HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.MODE_${mode}`)
              }}
            </label>
            <span
              v-if="isDaliPortal"
              class="text-xs text-slate-600 dark:text-slate-400"
            >
              {{
                $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.MODE_DALI_HELP')
              }}
            </span>
          </div>

          <template v-if="form.case.mode === 'internal' || isDaliPortal">
            <label for="community-case-requester" class="mb-0 font-medium">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.REQUESTER') }}
            </label>
            <select
              id="community-case-requester"
              v-model.number="form.case.requester_id"
              class="mb-0"
              data-test="community-case-requester"
            >
              <option :value="null" disabled>
                {{
                  $t(
                    'HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.REQUESTER_PLACEHOLDER'
                  )
                }}
              </option>
              <option v-for="agent in agents" :key="agent.id" :value="agent.id">
                {{ agent.name }}
              </option>
            </select>
          </template>

          <label for="community-case-assignee" class="mb-0 font-medium">
            {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.ASSIGNEE') }}
          </label>
          <select
            id="community-case-assignee"
            v-model.number="form.case.assignee_id"
            class="mb-0"
            data-test="community-case-assignee"
          >
            <option :value="null">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.NONE') }}
            </option>
            <option v-for="agent in agents" :key="agent.id" :value="agent.id">
              {{ agent.name }}
            </option>
          </select>

          <label for="community-case-team" class="mb-0 font-medium">
            {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.TEAM') }}
          </label>
          <select
            id="community-case-team"
            v-model.number="form.case.team_id"
            class="mb-0"
            data-test="community-case-team"
          >
            <option :value="null">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.NONE') }}
            </option>
            <option v-for="team in teams" :key="team.id" :value="team.id">
              {{ team.name }}
            </option>
          </select>

          <template v-if="isDaliPortal">
            <label for="community-case-fault-team" class="mb-0 font-medium">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.FAULT_TEAM') }}
            </label>
            <div class="flex flex-col gap-1">
              <select
                id="community-case-fault-team"
                v-model.number="form.case.fault_team_id"
                class="mb-0"
                data-test="community-case-fault-team"
              >
                <option :value="null">
                  {{
                    $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.SAME_TEAM')
                  }}
                </option>
                <option v-for="team in teams" :key="team.id" :value="team.id">
                  {{ team.name }}
                </option>
              </select>
              <span class="text-xs text-slate-600 dark:text-slate-400">
                {{
                  $t(
                    'HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.FAULT_TEAM_HELP'
                  )
                }}
              </span>
            </div>
          </template>

          <label for="community-case-priority" class="mb-0 font-medium">
            {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.PRIORITY') }}
          </label>
          <select
            id="community-case-priority"
            v-model="form.case.priority"
            class="mb-0"
            data-test="community-case-priority"
          >
            <option
              v-for="priority in CASE_PRIORITIES"
              :key="priority"
              :value="priority"
            >
              {{
                $t(
                  `HELP_CENTER.PORTAL.EDIT.COMMUNITY.CHAT_CASE.PRIORITY_${priority}`
                )
              }}
            </option>
          </select>
        </div>
      </div>

      <div v-else-if="tab === 'investigate'" class="flex flex-col gap-4">
        <label class="flex items-start gap-2 mb-0">
          <input
            v-model="form.deep_review.enabled"
            type="checkbox"
            class="mt-1"
            data-test="community-deep-review"
          />
          <span>
            <span class="block text-sm font-medium">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.DEEP_REVIEW.LABEL') }}
            </span>
            <span class="block text-xs text-slate-600 dark:text-slate-400">
              {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.DEEP_REVIEW.HELP') }}
            </span>
          </span>
        </label>

        <div v-if="form.deep_review.enabled" class="flex flex-col gap-2 ml-6">
          <span class="text-sm font-medium dark:text-slate-100">
            {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.DEEP_REVIEW.NO_CAUSE') }}
          </span>
          <label
            v-for="option in NO_CAUSE"
            :key="option"
            class="flex items-start gap-2 mb-0 text-sm"
          >
            <input
              v-model="form.deep_review.no_cause"
              type="radio"
              class="mt-1"
              :value="option"
              :data-test="`community-no-cause-${option}`"
            />
            <span>
              {{
                $t(
                  `HELP_CENTER.PORTAL.EDIT.COMMUNITY.DEEP_REVIEW.NO_CAUSE_${option}`
                )
              }}
              <span class="block text-xs text-slate-600 dark:text-slate-400">
                {{
                  $t(
                    `HELP_CENTER.PORTAL.EDIT.COMMUNITY.DEEP_REVIEW.NO_CAUSE_${option}_HELP`
                  )
                }}
              </span>
            </span>
          </label>
          <span
            v-if="form.deep_review.no_cause === 'ask' && !form.case.enabled"
            class="text-xs text-red-600 dark:text-red-400"
            data-test="community-no-cause-needs-case"
          >
            {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.DEEP_REVIEW.NEEDS_CASE') }}
          </span>
        </div>
      </div>

      <div v-else class="flex flex-col gap-2">
        <span class="text-sm font-medium">
          {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.LIMITS.TITLE') }}
        </span>
        <span class="text-xs text-slate-600 dark:text-slate-400">
          {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.LIMITS.HELP') }}
        </span>
        <div
          v-for="limit in visibleLimits"
          :key="limit.name"
          class="flex items-center gap-3 text-sm"
        >
          <label :for="`community-limit-${limit.name}`" class="w-64 mb-0">
            {{ $t(`HELP_CENTER.PORTAL.EDIT.COMMUNITY.LIMITS.${limit.name}`) }}
          </label>
          <input
            :id="`community-limit-${limit.name}`"
            v-model.number="form.limits[limit.name]"
            type="number"
            :min="limit.min"
            :max="limit.max"
            class="mb-0 w-28"
            :data-test="`community-limit-${limit.name}`"
          />
        </div>
      </div>
    </div>

    <template #footer-right>
      <woot-button
        :is-loading="uiFlags.isUpdating"
        :is-disabled="!portal"
        data-test="community-save"
        @click="save"
      >
        {{ $t('HELP_CENTER.PORTAL.EDIT.COMMUNITY.SAVE') }}
      </woot-button>
    </template>
  </SettingsLayout>
</template>
