<script setup>
// Centro de ayuda · Comunidad (docs/centro_ayuda_comunidad_plan.md F2): moderar los comentarios del portal.
// Pendientes primero; aprobar, rechazar, ocultar, marcar «solución» y «pasar al artículo».
import Spinner from 'shared/components/Spinner.vue';
import EmptyState from 'dashboard/components/widgets/EmptyState.vue';
import TableFooter from 'dashboard/components/widgets/TableFooter.vue';
import PortalCommentsAPI from 'dashboard/api/helpCenter/portalComments';
import PortalChats from './PortalChats.vue';
import PortalChatReport from './PortalChatReport.vue';
import PortalSupportSolutions from './PortalSupportSolutions.vue';
import PortalSupportReport from './PortalSupportReport.vue';
import { useAdmin } from 'dashboard/composables/useAdmin';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { dynamicTime } from 'shared/helpers/timeHelper';
import { useAlert } from 'dashboard/composables';
import { useStoreGetters, useStore } from 'dashboard/composables/store';
import { useRoute, useRouter } from 'dashboard/composables/route';
import { useI18n } from 'dashboard/composables/useI18n';
import { computed, ref, watch } from 'vue';

const STATUSES = ['pending', 'approved', 'rejected', 'hidden'];
const FEEDBACK_TAB = 'feedback'; // F3: «¿Te sirvió este artículo?» por artículo
const CHAT_TAB = 'chat'; // F6: reporte del chat del portal
const CHATS_TAB = 'chats'; // Soporte eficiente E3: las pláticas completas
const TABS = [...STATUSES, FEEDBACK_TAB, CHAT_TAB, CHATS_TAB];
// Agente de soporte F12: «Soluciones», solo en el portal de Dali y para administradores.
const SOLUTIONS_TAB = 'solutions';
const RESULTS_TAB = 'results'; // Soporte eficiente F3: cómo terminaron las revisiones
const KIND_CLASSES = {
  opinion: 'bg-slate-100 text-slate-700 dark:bg-slate-700 dark:text-slate-100',
  suggestion:
    'bg-amber-100 text-amber-800 dark:bg-amber-800 dark:text-amber-100',
  solution: 'bg-green-100 text-green-800 dark:bg-green-800 dark:text-green-100',
  question: 'bg-sky-100 text-sky-800 dark:bg-sky-800 dark:text-sky-100',
};

const getters = useStoreGetters();
const store = useStore();
const route = useRoute();
const router = useRouter();
const { t } = useI18n();
const { isAdmin } = useAdmin();

const accountId = getters.getCurrentAccountId;
const portal = computed(() =>
  getters['portals/portalBySlug'].value(route.params.portalSlug)
);
const commentsOn = computed(() =>
  Boolean(
    portal.value && portal.value.community && portal.value.community.comments
  )
);

// La pestaña va en la dirección (?tab=chats): así se abre desde un caso.
const status = ref(
  TABS.includes(route.query.tab) ? route.query.tab : 'pending'
);
const page = ref(1);
const comments = ref([]);
const counts = ref({ pending: 0, approved: 0, rejected: 0, hidden: 0 });
const total = ref(0);
const perPage = ref(25);
const loading = ref(false);
const busyId = ref(null);
const lastPending = ref(null);

const chatOn = computed(() =>
  Boolean(portal.value && portal.value.community && portal.value.community.chat)
);

const feedbackRows = ref([]);
const isFeedbackTab = computed(() => status.value === FEEDBACK_TAB);
const isChatTab = computed(() => status.value === CHAT_TAB);
const isChatsTab = computed(() => status.value === CHATS_TAB);
const isSolutionsTab = computed(() => status.value === SOLUTIONS_TAB);
const isResultsTab = computed(() => status.value === RESULTS_TAB);
const tabKeys = computed(() =>
  portal.value && portal.value.dali_portal && isAdmin.value
    ? [...TABS, SOLUTIONS_TAB, RESULTS_TAB]
    : TABS
);
const tabIndex = computed(() => tabKeys.value.indexOf(status.value));
const tabs = computed(() =>
  tabKeys.value.map(key => ({
    key,
    name: t(`HELP_CENTER.COMMUNITY_MODERATION.TABS.${key.toUpperCase()}`),
    count: counts.value[key] || 0,
  }))
);
const settingsUrl = computed(() =>
  frontendURL(
    `accounts/${accountId.value}/portals/${route.params.portalSlug}/edit/community`
  )
);

function syncPendingInSidebar(pending) {
  lastPending.value = pending;
  if (!portal.value || portal.value.community_pending_count === pending) return;
  store.dispatch('portals/updatePortal', {
    ...portal.value,
    community_pending_count: pending,
  });
}

async function loadFeedbacks() {
  loading.value = true;
  try {
    const { data } = await PortalCommentsAPI.feedbacks({
      portalSlug: route.params.portalSlug,
    });
    feedbackRows.value = data.payload;
  } catch (error) {
    useAlert(t('HELP_CENTER.COMMUNITY_MODERATION.LOAD_ERROR'));
  } finally {
    loading.value = false;
  }
}

// Al entrar directo a otra pestaña, el número de «Pendientes» también se ve.
async function loadCounts() {
  try {
    const { data } = await PortalCommentsAPI.get({
      portalSlug: route.params.portalSlug,
      status: 'pending',
      page: 1,
    });
    counts.value = data.meta.counts;
    syncPendingInSidebar(data.meta.counts.pending || 0);
  } catch (error) {
    // Solo es el número: la pestaña abierta avisa si algo falla.
  }
}

async function load() {
  if (isChatTab.value || isChatsTab.value || isSolutionsTab.value) return; // cargan lo suyo
  if (isFeedbackTab.value) {
    await loadFeedbacks();
    return;
  }
  loading.value = true;
  try {
    const { data } = await PortalCommentsAPI.get({
      portalSlug: route.params.portalSlug,
      status: status.value,
      page: page.value,
    });
    comments.value = data.payload;
    counts.value = data.meta.counts;
    total.value = data.meta.total;
    perPage.value = data.meta.per_page;
    syncPendingInSidebar(data.meta.counts.pending || 0);
  } catch (error) {
    useAlert(t('HELP_CENTER.COMMUNITY_MODERATION.LOAD_ERROR'));
  } finally {
    loading.value = false;
  }
}

// El portal puede llegar después que los comentarios: el número del menú se acomoda cuando llegue.
watch(portal, () => {
  if (lastPending.value !== null) syncPendingInSidebar(lastPending.value);
});

watch(
  () => route.params.portalSlug,
  () => {
    page.value = 1;
    load();
    if (!STATUSES.includes(status.value)) loadCounts();
  },
  { immediate: true }
);

// «Ver plática» del reporte, atrás y adelante.
watch(
  () => route.query.tab,
  tab => {
    const wanted = tabKeys.value.includes(tab) ? tab : 'pending';
    if (wanted === status.value) return;
    status.value = wanted;
    page.value = 1;
    load();
  }
);

function onTabChange(index) {
  status.value = tabKeys.value[index];
  page.value = 1;
  router.replace({ query: { tab: status.value } }).catch(() => {});
  load();
}

function onPageChange(newPage) {
  page.value = newPage;
  load();
}

async function moderate(comment, changes, messageKey) {
  busyId.value = comment.id;
  try {
    await PortalCommentsAPI.moderate({
      portalSlug: route.params.portalSlug,
      commentId: comment.id,
      ...changes,
    });
    useAlert(t(`HELP_CENTER.COMMUNITY_MODERATION.DONE.${messageKey}`));
    await load();
  } catch (error) {
    useAlert(t('HELP_CENTER.COMMUNITY_MODERATION.ERROR'));
  } finally {
    busyId.value = null;
  }
}

const approve = c => moderate(c, { status: 'approved' }, 'APPROVED');
const reject = c => moderate(c, { status: 'rejected' }, 'REJECTED');
const hide = c => moderate(c, { status: 'hidden' }, 'HIDDEN');
const toggleSolution = c =>
  moderate(
    c,
    { solution: !c.solution },
    c.solution ? 'SOLUTION_OFF' : 'SOLUTION_ON'
  );

function articleUrl(comment) {
  return frontendURL(
    `accounts/${accountId.value}/portals/${route.params.portalSlug}/${comment.article.locale}/articles/${comment.article.id}`
  );
}

function publicUrl(comment) {
  return `/hc/${route.params.portalSlug}/articles/${comment.article.slug}`;
}

// «Pasar al artículo»: copia el texto y abre el editor del artículo en otra pestaña para pegarlo donde convenga.
async function passToArticle(comment) {
  await copyTextToClipboard(comment.body);
  useAlert(t('HELP_CENTER.COMMUNITY_MODERATION.COPIED'));
  const { href } = router.resolve(articleUrl(comment));
  window.open(href, '_blank', 'noopener');
}

const kindLabel = kind => t(`HELP_CENTER.COMMUNITY_MODERATION.KINDS.${kind}`);
const kindClass = kind => KIND_CLASSES[kind] || KIND_CLASSES.opinion;
const when = time => dynamicTime(time);
const authorLine = comment => {
  const parts = [comment.author_email];
  if (comment.author_accounts && comment.author_accounts.length) {
    parts.push(comment.author_accounts.join(', '));
  }
  return parts.filter(Boolean).join(' · ');
};
</script>

<template>
  <div
    class="flex flex-col w-full max-w-full overflow-auto bg-white dark:bg-slate-900"
    data-test="community-moderation"
  >
    <div
      class="flex flex-wrap items-center justify-between gap-2 px-4 py-3 border-b border-slate-50 dark:border-slate-700"
    >
      <div>
        <h1 class="mb-0 text-xl font-medium text-slate-900 dark:text-slate-50">
          {{ $t('HELP_CENTER.COMMUNITY_MODERATION.TITLE') }}
        </h1>
        <p class="mb-0 text-sm text-slate-600 dark:text-slate-300">
          {{ $t('HELP_CENTER.COMMUNITY_MODERATION.SUBTITLE') }}
        </p>
      </div>
      <router-link :to="settingsUrl">
        <woot-button size="small" variant="smooth" color-scheme="secondary">
          {{ $t('HELP_CENTER.COMMUNITY_MODERATION.SETTINGS') }}
        </woot-button>
      </router-link>
    </div>

    <p
      v-if="portal && !commentsOn"
      class="px-4 py-3 mb-0 text-sm text-amber-800 bg-amber-50 dark:bg-amber-900 dark:text-amber-100"
      data-test="community-off"
    >
      {{ $t('HELP_CENTER.COMMUNITY_MODERATION.TURNED_OFF') }}
    </p>

    <woot-tabs
      class="px-4"
      :index="tabIndex"
      :border="false"
      @change="onTabChange"
    >
      <woot-tabs-item
        v-for="tab in tabs"
        :key="tab.key"
        :name="tab.name"
        :count="tab.count"
        :show-badge="tab.key === 'pending'"
        :data-test="`community-tab-${tab.key}`"
      />
    </woot-tabs>

    <PortalSupportSolutions v-if="isSolutionsTab" />
    <PortalSupportReport v-else-if="isResultsTab" />
    <PortalChats v-else-if="isChatsTab" />
    <PortalChatReport v-else-if="isChatTab" :chat-on="chatOn" />
    <div
      v-else-if="isFeedbackTab"
      class="flex flex-col"
      data-test="community-feedbacks"
    >
      <div
        v-if="loading && !feedbackRows.length"
        class="flex items-center justify-center px-4 py-6"
      >
        <Spinner />
      </div>
      <EmptyState
        v-else-if="!feedbackRows.length"
        :title="$t('HELP_CENTER.COMMUNITY_MODERATION.FEEDBACK.EMPTY')"
      />
      <template v-else>
        <p class="px-4 pt-3 mb-0 text-sm text-slate-600 dark:text-slate-300">
          {{ $t('HELP_CENTER.COMMUNITY_MODERATION.FEEDBACK.INTRO') }}
        </p>
        <div
          v-for="row in feedbackRows"
          :key="row.article.id"
          class="px-4 py-3 border-b border-slate-50 dark:border-slate-800"
          :data-test="`feedback-article-${row.article.id}`"
        >
          <div class="flex flex-wrap items-center gap-3">
            <router-link
              :to="articleUrl(row)"
              class="font-medium text-woot-600 hover:underline"
            >
              {{ row.article.title }}
            </router-link>
            <span class="text-sm text-green-700 dark:text-green-300">
              {{
                $t('HELP_CENTER.COMMUNITY_MODERATION.FEEDBACK.UP', {
                  count: row.up,
                })
              }}
            </span>
            <span class="text-sm text-red-600 dark:text-red-300">
              {{
                $t('HELP_CENTER.COMMUNITY_MODERATION.FEEDBACK.DOWN', {
                  count: row.down,
                })
              }}
            </span>
            <span
              v-if="row.chat_up || row.chat_down"
              class="text-sm text-slate-600 dark:text-slate-300"
              data-test="feedback-chat"
            >
              {{
                $t('HELP_CENTER.COMMUNITY_MODERATION.FEEDBACK.CHAT_UP', {
                  count: row.chat_up,
                })
              }}
              ·
              {{
                $t('HELP_CENTER.COMMUNITY_MODERATION.FEEDBACK.CHAT_DOWN', {
                  count: row.chat_down,
                })
              }}
            </span>
          </div>
          <ul v-if="row.reasons.length" class="mt-2 mb-0 ml-4 list-disc">
            <li
              v-for="reason in row.reasons"
              :key="reason.created_at + reason.text"
              class="text-sm text-slate-700 dark:text-slate-200"
            >
              <span class="whitespace-pre-line">{{ reason.text }}</span>
              <span class="ml-1 text-xs text-slate-500">
                {{ when(reason.created_at) }}
              </span>
            </li>
          </ul>
        </div>
      </template>
    </div>
    <div
      v-else-if="loading && !comments.length"
      class="flex items-center justify-center px-4 py-6 text-base text-slate-600 dark:text-slate-200"
    >
      <Spinner />
    </div>
    <EmptyState
      v-else-if="!comments.length"
      :title="$t('HELP_CENTER.COMMUNITY_MODERATION.EMPTY')"
    />
    <div v-else class="flex flex-col">
      <div
        v-for="comment in comments"
        :key="comment.id"
        class="px-4 py-4 border-b border-slate-50 dark:border-slate-800"
        :data-test="`moderation-comment-${comment.id}`"
      >
        <div class="flex flex-wrap items-center gap-2 text-sm">
          <span
            class="px-2 py-0.5 rounded-full text-xs font-medium"
            :class="kindClass(comment.kind)"
          >
            {{ kindLabel(comment.kind) }}
          </span>
          <span
            v-if="comment.solution"
            class="px-2 py-0.5 rounded-full text-xs font-semibold bg-green-600 text-white"
          >
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.SOLUTION_BADGE') }}
          </span>
          <!-- Del foro al chat (F2, D4): que no se apruebe con datos de su cuenta sin darse cuenta -->
          <span
            v-if="comment.account_problem"
            class="px-2 py-0.5 rounded-full text-xs font-medium bg-amber-100 text-amber-800 dark:bg-amber-800 dark:text-amber-100"
            :title="$t('HELP_CENTER.COMMUNITY_MODERATION.ACCOUNT_PROBLEM_HINT')"
            data-test="moderation-account-problem"
          >
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.ACCOUNT_PROBLEM') }}
          </span>
          <span class="font-medium text-slate-800 dark:text-slate-100">
            {{ comment.author_name }}
          </span>
          <span class="text-slate-500 dark:text-slate-400">
            {{ authorLine(comment) }}
          </span>
          <span class="text-slate-500 dark:text-slate-400">
            {{ when(comment.created_at) }}
          </span>
          <span
            v-if="comment.votes_count"
            class="text-slate-500 dark:text-slate-400"
          >
            {{
              $t('HELP_CENTER.COMMUNITY_MODERATION.VOTES', {
                count: comment.votes_count,
              })
            }}
          </span>
        </div>
        <div class="mt-1 text-sm text-slate-600 dark:text-slate-300">
          <span>{{ $t('HELP_CENTER.COMMUNITY_MODERATION.IN_ARTICLE') }}</span>
          <router-link
            :to="articleUrl(comment)"
            class="font-medium text-woot-600 hover:underline"
          >
            {{ comment.article.title }}
          </router-link>
          <a
            :href="publicUrl(comment)"
            target="_blank"
            rel="noopener noreferrer"
            class="ml-2 text-xs text-slate-500 hover:underline"
          >
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.VIEW_PUBLIC') }}
          </a>
        </div>
        <p
          v-if="comment.parent"
          class="mt-2 mb-0 pl-3 text-sm italic border-l-2 border-slate-100 dark:border-slate-700 text-slate-500 dark:text-slate-400"
        >
          {{
            $t('HELP_CENTER.COMMUNITY_MODERATION.REPLY_TO', {
              name: comment.parent.author_name,
            })
          }}
          {{ comment.parent.body }}
        </p>
        <p
          class="mt-2 mb-0 text-base break-words text-slate-800 dark:text-slate-100"
        >
          <span class="whitespace-pre-line">{{ comment.body }}</span>
        </p>
        <div class="flex flex-wrap gap-2 mt-3">
          <woot-button
            v-if="comment.status !== 'approved'"
            size="small"
            color-scheme="success"
            :is-loading="busyId === comment.id"
            data-test="moderation-approve"
            @click="approve(comment)"
          >
            {{
              comment.status === 'hidden'
                ? $t('HELP_CENTER.COMMUNITY_MODERATION.ACTIONS.REPUBLISH')
                : $t('HELP_CENTER.COMMUNITY_MODERATION.ACTIONS.APPROVE')
            }}
          </woot-button>
          <woot-button
            v-if="comment.status === 'pending'"
            size="small"
            variant="smooth"
            color-scheme="alert"
            :is-disabled="busyId === comment.id"
            data-test="moderation-reject"
            @click="reject(comment)"
          >
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.ACTIONS.REJECT') }}
          </woot-button>
          <woot-button
            v-if="comment.status === 'approved'"
            size="small"
            variant="smooth"
            color-scheme="success"
            :is-disabled="busyId === comment.id"
            data-test="moderation-solution"
            @click="toggleSolution(comment)"
          >
            {{
              comment.solution
                ? $t('HELP_CENTER.COMMUNITY_MODERATION.ACTIONS.SOLUTION_OFF')
                : $t('HELP_CENTER.COMMUNITY_MODERATION.ACTIONS.SOLUTION_ON')
            }}
          </woot-button>
          <woot-button
            v-if="comment.status === 'approved'"
            size="small"
            variant="smooth"
            color-scheme="secondary"
            :is-disabled="busyId === comment.id"
            data-test="moderation-hide"
            @click="hide(comment)"
          >
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.ACTIONS.HIDE') }}
          </woot-button>
          <woot-button
            size="small"
            variant="smooth"
            color-scheme="primary"
            data-test="moderation-pass"
            @click="passToArticle(comment)"
          >
            {{ $t('HELP_CENTER.COMMUNITY_MODERATION.ACTIONS.PASS') }}
          </woot-button>
        </div>
        <p
          v-if="comment.moderated_by"
          class="mt-2 mb-0 text-xs text-slate-500 dark:text-slate-400"
        >
          {{
            $t('HELP_CENTER.COMMUNITY_MODERATION.MODERATED_BY', {
              name: comment.moderated_by,
              when: when(comment.moderated_at),
            })
          }}
        </p>
      </div>
      <TableFooter
        :current-page="page"
        :total-count="total"
        :page-size="perPage"
        @pageChange="onPageChange"
      />
    </div>
  </div>
</template>
