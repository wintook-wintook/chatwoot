<script setup>
// Soporte eficiente · E3 (docs/soporte_eficiente_plan.md §3 bis): las pláticas completas del chat del portal, para el equipo.
// Solo lectura. La abierta va en la dirección (?tab=chats&chat=12): así se abre desde un caso o desde el reporte.
import Spinner from 'shared/components/Spinner.vue';
import EmptyState from 'dashboard/components/widgets/EmptyState.vue';
import TableFooter from 'dashboard/components/widgets/TableFooter.vue';
import PortalCommentsAPI from 'dashboard/api/helpCenter/portalComments';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { messageTimestamp } from 'shared/helpers/timeHelper';
import { useMessageFormatter } from 'shared/composables/useMessageFormatter';
import { useAlert } from 'dashboard/composables';
import { useStoreGetters } from 'dashboard/composables/store';
import { useRoute, useRouter } from 'dashboard/composables/route';
import { useI18n } from 'dashboard/composables/useI18n';
import { computed, onBeforeUnmount, ref, watch } from 'vue';

const T = 'HELP_CENTER.COMMUNITY_MODERATION.CHATS';
const RESULTS = ['case', 'unanswered', 'down', 'up'];
const RESULT_CLASSES = {
  case: 'bg-sky-100 text-sky-800 dark:bg-sky-800 dark:text-sky-100',
  unanswered:
    'bg-amber-100 text-amber-800 dark:bg-amber-800 dark:text-amber-100',
  down: 'bg-red-100 text-red-800 dark:bg-red-800 dark:text-red-100',
  up: 'bg-green-100 text-green-800 dark:bg-green-800 dark:text-green-100',
};
const SEARCH_WAIT = 300;

const getters = useStoreGetters();
const route = useRoute();
const router = useRouter();
const { t } = useI18n();
const { formatMessage } = useMessageFormatter();
const accountId = getters.getCurrentAccountId;

const query = ref('');
const result = ref('');
const from = ref('');
const to = ref('');
const page = ref(1);
const rows = ref([]);
const total = ref(0);
const perPage = ref(25);
const loading = ref(false);
const openChat = ref(null);
const messages = ref([]);

const openId = computed(() => Number(route.query.chat) || null);
const filtered = computed(() =>
  Boolean(query.value.trim() || result.value || from.value || to.value)
);

// Del día elegido a segundos, en la hora de quien mira. «Hasta» incluye ese día.
function daySeconds(value, addDays = 0) {
  if (!value) return undefined;
  const [year, month, day] = value.split('-').map(Number);
  return new Date(year, month - 1, day + addDays).getTime() / 1000;
}

// Si se cambia el filtro antes de que conteste, gana lo último.
let request = 0;
async function load() {
  request += 1;
  const current = request;
  loading.value = true;
  try {
    const { data } = await PortalCommentsAPI.chats({
      portalSlug: route.params.portalSlug,
      q: query.value.trim() || undefined,
      result: result.value || undefined,
      from: daySeconds(from.value),
      to: daySeconds(to.value, 1),
      page: page.value,
    });
    if (current !== request) return;
    rows.value = data.payload;
    total.value = data.meta.total;
    perPage.value = data.meta.per_page;
  } catch (error) {
    useAlert(t('HELP_CENTER.COMMUNITY_MODERATION.LOAD_ERROR'));
  } finally {
    if (current === request) loading.value = false;
  }
}

const show = chatId =>
  router
    .push({ query: { tab: 'chats', chat: chatId || undefined } })
    .catch(() => {});

async function loadChat() {
  const id = openId.value;
  openChat.value = null;
  messages.value = [];
  if (!id) return;
  try {
    const { data } = await PortalCommentsAPI.chat({
      portalSlug: route.params.portalSlug,
      id,
    });
    if (id !== openId.value) return;
    openChat.value = data.chat;
    messages.value = data.messages;
  } catch (error) {
    useAlert(t(`${T}.NOT_FOUND`));
    show(null);
  }
}

function reload() {
  page.value = 1;
  load();
}

let timer = null;
watch(query, () => {
  clearTimeout(timer);
  timer = setTimeout(reload, SEARCH_WAIT);
});
onBeforeUnmount(() => clearTimeout(timer));
watch([result, from, to], reload);
watch(() => route.params.portalSlug, reload, { immediate: true });
watch(openId, loadChat, { immediate: true });

function onPageChange(newPage) {
  page.value = newPage;
  load();
}

const caseUrl = ticket =>
  frontendURL(`accounts/${accountId.value}/tickets/${ticket.id}`);
const conversationUrl = chat =>
  frontendURL(
    `accounts/${accountId.value}/conversations/${chat.conversation_id}`
  );
const articleUrl = article =>
  frontendURL(
    `accounts/${accountId.value}/portals/${route.params.portalSlug}/${article.locale}/articles/${article.id}`
  );
const when = time => messageTimestamp(time, 'd/MM/yyyy h:mm a');
const personLine = chat =>
  [chat.author_email, chat.companies.join(', ')].filter(Boolean).join(' · ');
const rowLine = chat =>
  [chat.author_name, personLine(chat), chat.channel, when(chat.last_message_at)]
    .filter(Boolean)
    .join(' · ');
const isUser = message => message.role === 'user';
</script>

<template>
  <div class="flex flex-col" data-test="community-chats">
    <template v-if="openId">
      <div
        class="flex flex-wrap items-center gap-3 px-4 py-3 border-b border-slate-50 dark:border-slate-800"
      >
        <woot-button
          size="small"
          variant="smooth"
          color-scheme="secondary"
          icon="chevron-left"
          data-test="community-chat-back"
          @click="show(null)"
        >
          {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHATS.BACK') }}
        </woot-button>
        <div v-if="openChat" class="min-w-0">
          <p
            class="mb-0 font-medium truncate text-slate-900 dark:text-slate-50"
          >
            {{ openChat.author_name }}
          </p>
          <p class="mb-0 text-sm text-slate-600 dark:text-slate-300">
            {{ personLine(openChat) }}
          </p>
          <router-link
            v-if="openChat.conversation_id"
            :to="conversationUrl(openChat)"
            class="text-sm font-medium text-woot-600 hover:underline"
            data-test="community-chat-conversation"
          >
            {{
              $t('HELP_CENTER.COMMUNITY_MODERATION.CHATS.CONVERSATION', {
                channel: openChat.channel,
                id: openChat.conversation_id,
              })
            }}
          </router-link>
        </div>
      </div>
      <div v-if="!openChat" class="flex justify-center px-4 py-6">
        <Spinner />
      </div>
      <div
        v-else
        class="flex flex-col w-full max-w-4xl gap-5 px-4 py-5"
        data-test="community-chat-messages"
      >
        <div
          v-for="message in messages"
          :key="message.id"
          class="flex flex-col max-w-[85%]"
          :class="isUser(message) ? 'self-end items-end' : 'self-start'"
          :data-test="`community-chat-message-${message.role}`"
        >
          <span class="mb-1 text-xs text-slate-500 dark:text-slate-400">
            <span class="font-medium">{{ message.author_name }}</span>
            · {{ when(message.created_at) }}
            <template v-if="message.company_name">
              · {{ message.company_name }}
            </template>
          </span>
          <div
            class="px-3 py-2 text-sm break-words rounded-lg text-slate-800 dark:text-slate-100"
            :class="
              isUser(message)
                ? 'bg-woot-50 dark:bg-woot-800'
                : 'bg-slate-50 dark:bg-slate-800'
            "
          >
            <span v-if="isUser(message)" class="whitespace-pre-line">{{
              message.content
            }}</span>
            <div v-else v-dompurify-html="formatMessage(message.content)" />
          </div>
          <div
            v-if="message.session"
            class="w-full px-3 py-2 mt-2 text-sm border border-solid rounded-lg border-slate-100 text-slate-700 dark:border-slate-700 dark:text-slate-200"
            data-test="community-chat-session"
          >
            <p class="mb-1 font-medium">
              {{
                $t('HELP_CENTER.COMMUNITY_MODERATION.CHATS.SESSION', {
                  problem: message.session.problem,
                })
              }}
            </p>
            <ul
              v-if="message.session.findings.length"
              class="mb-0 ml-4 list-disc"
            >
              <li v-for="finding in message.session.findings" :key="finding">
                {{ finding }}
              </li>
            </ul>
            <p v-else class="mb-0">
              {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHATS.NO_FINDINGS') }}
            </p>
            <p class="mb-0" data-test="community-chat-outcome">
              {{
                $t(
                  `HELP_CENTER.COMMUNITY_MODERATION.RESULTS.STATUS.${message.session.status}`
                )
              }}
            </p>
            <router-link
              v-if="message.session.case_ticket"
              :to="caseUrl(message.session.case_ticket)"
              class="font-medium text-woot-600 hover:underline"
            >
              {{
                $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.CASE', {
                  folio: message.session.case_ticket.folio,
                })
              }}
            </router-link>
          </div>
          <div
            v-if="!isUser(message)"
            class="flex flex-wrap gap-3 mt-1 text-xs text-slate-600 dark:text-slate-300"
          >
            <span v-if="message.answered === false">
              {{
                $t('HELP_CENTER.COMMUNITY_MODERATION.CHATS.RESULT.unanswered')
              }}
            </span>
            <span v-if="message.rating">
              {{
                $t(
                  `HELP_CENTER.COMMUNITY_MODERATION.CHATS.RESULT.${message.rating}`
                )
              }}
            </span>
            <span v-if="message.reason">
              {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.REASON') }}:
              {{ message.reason }}
            </span>
            <router-link
              v-for="article in message.articles"
              :key="article.id"
              :to="articleUrl(article)"
              class="text-woot-600 hover:underline"
            >
              {{ article.title }}
            </router-link>
            <router-link
              v-if="message.case_ticket"
              :to="caseUrl(message.case_ticket)"
              class="font-medium text-woot-600 hover:underline"
              data-test="community-chat-case"
            >
              {{
                $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.CASE', {
                  folio: message.case_ticket.folio,
                })
              }}
            </router-link>
          </div>
        </div>
      </div>
    </template>

    <template v-else>
      <div class="flex flex-wrap items-end gap-3 px-4 pt-3">
        <label class="flex-1 mb-0 min-w-[14rem]">
          {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHATS.SEARCH') }}
          <input
            v-model="query"
            type="text"
            maxlength="100"
            class="!mb-0"
            :placeholder="
              $t('HELP_CENTER.COMMUNITY_MODERATION.CHATS.SEARCH_PLACEHOLDER')
            "
            data-test="community-chats-search"
          />
        </label>
        <label class="mb-0">
          {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHATS.RESULT_LABEL') }}
          <select
            v-model="result"
            class="!mb-0"
            data-test="community-chats-result"
          >
            <option value="">
              {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHATS.ALL') }}
            </option>
            <option v-for="key in RESULTS" :key="key" :value="key">
              {{ $t(`HELP_CENTER.COMMUNITY_MODERATION.CHATS.RESULT.${key}`) }}
            </option>
          </select>
        </label>
        <label class="mb-0">
          {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHATS.FROM') }}
          <input v-model="from" type="date" :max="to" class="!mb-0" />
        </label>
        <label class="mb-0">
          {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHATS.TO') }}
          <input v-model="to" type="date" :min="from" class="!mb-0" />
        </label>
      </div>
      <p class="px-4 pt-2 mb-0 text-sm text-slate-600 dark:text-slate-300">
        {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHATS.INTRO') }}
      </p>
      <div v-if="loading && !rows.length" class="flex justify-center px-4 py-6">
        <Spinner />
      </div>
      <EmptyState
        v-else-if="!rows.length"
        :title="
          filtered
            ? $t('HELP_CENTER.COMMUNITY_MODERATION.CHATS.NONE')
            : $t('HELP_CENTER.COMMUNITY_MODERATION.CHATS.EMPTY')
        "
      />
      <template v-else>
        <button
          v-for="chat in rows"
          :key="chat.id"
          type="button"
          class="block w-full px-4 py-3 text-left border-0 border-b border-solid !rounded-none border-slate-50 hover:bg-slate-25 dark:border-slate-800 dark:hover:bg-slate-800"
          data-test="community-chats-row"
          @click="show(chat.id)"
        >
          <span class="flex flex-wrap items-center gap-2">
            <span
              class="min-w-0 font-medium break-words text-slate-900 dark:text-slate-50"
            >
              {{ chat.title }}
            </span>
            <span
              v-for="key in chat.results"
              :key="key"
              class="px-2 py-0.5 rounded-full text-xs font-medium"
              :class="RESULT_CLASSES[key]"
            >
              {{ $t(`HELP_CENTER.COMMUNITY_MODERATION.CHATS.RESULT.${key}`) }}
            </span>
          </span>
          <span class="block mt-1 text-sm text-slate-600 dark:text-slate-300">
            {{ rowLine(chat) }}
          </span>
        </button>
        <TableFooter
          :current-page="page"
          :total-count="total"
          :page-size="perPage"
          @pageChange="onPageChange"
        />
      </template>
    </template>
  </div>
</template>
