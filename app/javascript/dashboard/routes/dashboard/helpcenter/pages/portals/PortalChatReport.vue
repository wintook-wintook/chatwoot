<script setup>
// Centro de ayuda · Comunidad (docs/centro_ayuda_comunidad_plan.md F6): reporte del chat del portal.
// Preguntas que no supo contestar y respuestas con 👎; desde aquí se abre o se crea el artículo y se marca «Ya lo revisé».
import Spinner from 'shared/components/Spinner.vue';
import EmptyState from 'dashboard/components/widgets/EmptyState.vue';
import TableFooter from 'dashboard/components/widgets/TableFooter.vue';
import PortalCommentsAPI from 'dashboard/api/helpCenter/portalComments';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { dynamicTime } from 'shared/helpers/timeHelper';
import { useAlert } from 'dashboard/composables';
import { useStoreGetters } from 'dashboard/composables/store';
import { useRoute, useRouter } from 'dashboard/composables/route';
import { useI18n } from 'dashboard/composables/useI18n';
import { computed, ref, watch } from 'vue';

const props = defineProps({
  chatOn: { type: Boolean, default: true },
});

const VIEWS = ['unanswered', 'down'];

const getters = useStoreGetters();
const route = useRoute();
const router = useRouter();
const { t } = useI18n();
const accountId = getters.getCurrentAccountId;

const view = ref('unanswered');
const page = ref(1);
const rows = ref([]);
const counts = ref({ unanswered: 0, down: 0 });
const total = ref(0);
const perPage = ref(25);
const loading = ref(false);
const busyId = ref(null);

const emptyTitle = computed(() =>
  t(
    view.value === 'down'
      ? 'HELP_CENTER.COMMUNITY_MODERATION.CHAT.EMPTY_DOWN'
      : 'HELP_CENTER.COMMUNITY_MODERATION.CHAT.EMPTY_UNANSWERED'
  )
);
const viewButtons = computed(() =>
  VIEWS.map(key => ({
    key,
    label: t(
      `HELP_CENTER.COMMUNITY_MODERATION.CHAT.${
        key === 'down' ? 'DOWN' : 'UNANSWERED'
      }`
    ),
    count: counts.value[key] || 0,
  }))
);

async function load() {
  loading.value = true;
  try {
    const { data } = await PortalCommentsAPI.chatQuestions({
      portalSlug: route.params.portalSlug,
      view: view.value,
      page: page.value,
    });
    rows.value = data.payload;
    counts.value = data.meta.counts;
    total.value = data.meta.total;
    perPage.value = data.meta.per_page;
  } catch (error) {
    useAlert(t('HELP_CENTER.COMMUNITY_MODERATION.LOAD_ERROR'));
  } finally {
    loading.value = false;
  }
}

watch(() => route.params.portalSlug, load, { immediate: true });

function selectView(key) {
  view.value = key;
  page.value = 1;
  load();
}

function onPageChange(newPage) {
  page.value = newPage;
  load();
}

function articleUrl(article) {
  return frontendURL(
    `accounts/${accountId.value}/portals/${route.params.portalSlug}/${article.locale}/articles/${article.id}`
  );
}

// El caso que se levantó al acabarse los intentos del chat (docs/centro_ayuda_casos_plan.md F3).
function caseUrl(ticket) {
  return frontendURL(`accounts/${accountId.value}/tickets/${ticket.id}`);
}

function openChat(row) {
  router.push({ query: { tab: 'chats', chat: row.chat_id } }).catch(() => {});
}

function openInNewTab(path) {
  const { href } = router.resolve(path);
  window.open(href, '_blank', 'noopener');
}

// «Crear artículo»: copia la pregunta y abre un artículo nuevo en otra pestaña (en el idioma del primero citado o el del portal).
async function newArticle(row) {
  await copyTextToClipboard(row.question || '');
  useAlert(t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.COPIED'));
  const locale = row.articles.length
    ? row.articles[0].locale
    : route.params.locale || 'es';
  openInNewTab(
    frontendURL(
      `accounts/${accountId.value}/portals/${route.params.portalSlug}/${locale}/articles/new`
    )
  );
}

async function markReviewed(row) {
  busyId.value = row.id;
  try {
    await PortalCommentsAPI.reviewChatQuestion({
      portalSlug: route.params.portalSlug,
      id: row.id,
    });
    useAlert(t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.DONE'));
    await load();
  } catch (error) {
    useAlert(t('HELP_CENTER.COMMUNITY_MODERATION.ERROR'));
  } finally {
    busyId.value = null;
  }
}

const when = time => dynamicTime(time);
</script>

<template>
  <div class="flex flex-col" data-test="community-chat-report">
    <p
      v-if="!props.chatOn"
      class="px-4 py-3 mb-0 text-sm text-amber-800 bg-amber-50 dark:bg-amber-900 dark:text-amber-100"
      data-test="chat-report-off"
    >
      {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.TURNED_OFF') }}
    </p>
    <div class="flex flex-wrap items-center gap-2 px-4 pt-3">
      <woot-button
        v-for="button in viewButtons"
        :key="button.key"
        size="small"
        :variant="view === button.key ? '' : 'smooth'"
        color-scheme="secondary"
        :data-test="`chat-report-view-${button.key}`"
        @click="selectView(button.key)"
      >
        {{ button.label }} ({{ button.count }})
      </woot-button>
    </div>
    <p class="px-4 pt-2 mb-0 text-sm text-slate-600 dark:text-slate-300">
      {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.INTRO') }}
    </p>

    <div
      v-if="loading && !rows.length"
      class="flex items-center justify-center px-4 py-6"
    >
      <Spinner />
    </div>
    <EmptyState v-else-if="!rows.length" :title="emptyTitle" />
    <template v-else>
      <div
        v-for="row in rows"
        :key="row.id"
        class="px-4 py-4 border-b border-slate-50 dark:border-slate-800"
        :data-test="`chat-report-row-${row.id}`"
      >
        <div
          class="flex flex-wrap items-center gap-2 text-sm text-slate-500 dark:text-slate-400"
        >
          <span class="font-medium text-slate-800 dark:text-slate-100">
            {{ row.author_name }}
          </span>
          <span>{{ when(row.created_at) }}</span>
        </div>
        <p class="mt-2 mb-0 text-base text-slate-800 dark:text-slate-100">
          <span class="text-sm font-medium text-slate-500">
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.QUESTION') }}
          </span>
          <span class="whitespace-pre-line">{{ row.question }}</span>
        </p>
        <p
          class="mt-2 mb-0 pl-3 text-sm border-l-2 border-slate-100 dark:border-slate-700 text-slate-600 dark:text-slate-300"
        >
          <span class="font-medium text-slate-500">
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.ANSWER') }}
            <template v-if="row.attempt">
              {{
                $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.ATTEMPT', {
                  n: row.attempt + 1,
                })
              }}
            </template>
          </span>
          <span class="whitespace-pre-line">{{ row.answer }}</span>
        </p>
        <p
          v-if="row.reason"
          class="mt-2 mb-0 text-sm text-red-700 dark:text-red-300"
          data-test="chat-report-reason"
        >
          <span class="font-medium">
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.REASON') }}
          </span>
          <span class="whitespace-pre-line">{{ row.reason }}</span>
        </p>
        <div class="mt-2 text-sm text-slate-600 dark:text-slate-300">
          <template v-if="row.articles.length">
            <span>{{
              $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.SOURCES')
            }}</span>
            <router-link
              v-for="article in row.articles"
              :key="article.id"
              :to="articleUrl(article)"
              class="ml-2 font-medium text-woot-600 hover:underline"
            >
              {{ article.title }}
            </router-link>
          </template>
          <span v-else>
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.NO_SOURCES') }}
          </span>
        </div>
        <div class="flex flex-wrap gap-2 mt-3">
          <woot-button
            v-if="row.articles.length"
            size="small"
            variant="smooth"
            color-scheme="primary"
            data-test="chat-report-open"
            @click="openInNewTab(articleUrl(row.articles[0]))"
          >
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.OPEN_ARTICLE') }}
          </woot-button>
          <woot-button
            size="small"
            variant="smooth"
            color-scheme="primary"
            data-test="chat-report-new"
            @click="newArticle(row)"
          >
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.NEW_ARTICLE') }}
          </woot-button>
          <woot-button
            size="small"
            variant="smooth"
            color-scheme="secondary"
            data-test="chat-report-full"
            @click="openChat(row)"
          >
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.FULL_CHAT') }}
          </woot-button>
          <router-link
            v-if="row.case_ticket"
            :to="caseUrl(row.case_ticket)"
            class="self-center text-sm font-medium text-woot-600 hover:underline"
            data-test="chat-report-case"
          >
            {{
              $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.CASE', {
                folio: row.case_ticket.folio,
              })
            }}
          </router-link>
          <woot-button
            size="small"
            color-scheme="success"
            :is-loading="busyId === row.id"
            data-test="chat-report-reviewed"
            @click="markReviewed(row)"
          >
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.CHAT.REVIEWED') }}
          </woot-button>
        </div>
      </div>
      <TableFooter
        :current-page="page"
        :total-count="total"
        :page-size="perPage"
        @pageChange="onPageChange"
      />
    </template>
  </div>
</template>
