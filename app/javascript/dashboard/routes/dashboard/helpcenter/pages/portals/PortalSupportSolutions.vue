<script setup>
// Agente de soporte · F12 (docs/agente_soporte_plan.md §7, D12): «Soluciones» del Centro de ayuda de Dali.
// Lo que Dali aprendió de problemas resueltos: aprobar (corrigiendo el texto), descartar y ver cuántas veces funcionó.
// Solo en el portal de Dali y para un administrador de su cuenta (la API lo vuelve a revisar).
// F21 (D16e): la vista «Arreglos de Dali» muestra la bitácora de lo que arregló con botón (solo lectura).
import Spinner from 'shared/components/Spinner.vue';
import EmptyState from 'dashboard/components/widgets/EmptyState.vue';
import TableFooter from 'dashboard/components/widgets/TableFooter.vue';
import SupportSolutionsAPI from 'dashboard/api/helpCenter/supportSolutions';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { dynamicTime } from 'shared/helpers/timeHelper';
import { useAlert } from 'dashboard/composables';
import { useStoreGetters } from 'dashboard/composables/store';
import { useRoute } from 'dashboard/composables/route';
import { useI18n } from 'dashboard/composables/useI18n';
import { computed, ref, watch } from 'vue';

const VIEWS = ['pending', 'review', 'approved', 'discarded', 'fixes'];
const I18N = 'HELP_CENTER.COMMUNITY_MODERATION.SOLUTIONS';

const getters = useStoreGetters();
const route = useRoute();
const { t } = useI18n();
const accountId = getters.getCurrentAccountId;

const view = ref('pending');
const page = ref(1);
const rows = ref([]);
const counts = ref({});
const total = ref(0);
const perPage = ref(25);
const loading = ref(false);
const busyId = ref(null);
const editingId = ref(null);
const draft = ref({ title: '', steps: '' });

const viewButtons = computed(() =>
  VIEWS.map(key => ({
    key,
    label: t(`${I18N}.VIEWS.${key.toUpperCase()}`),
    count: counts.value[key] || 0,
  }))
);
const emptyTitle = computed(() =>
  t(`${I18N}.EMPTY.${view.value.toUpperCase()}`)
);

async function load() {
  loading.value = true;
  try {
    const { data } = await SupportSolutionsAPI.get({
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
  editingId.value = null;
  load();
}

function onPageChange(newPage) {
  page.value = newPage;
  load();
}

function startEdit(row) {
  editingId.value = row.id;
  draft.value = { title: row.title, steps: row.steps };
}

async function decide(row, decision) {
  busyId.value = row.id;
  const text = editingId.value === row.id ? draft.value : {};
  try {
    await SupportSolutionsAPI.decide({
      portalSlug: route.params.portalSlug,
      id: row.id,
      decision,
      ...text,
    });
    useAlert(t(`${I18N}.DONE.${decision.toUpperCase()}`));
    editingId.value = null;
    await load();
  } catch (error) {
    const message = error && error.response && error.response.data;
    useAlert(
      (message && message.error) || t('HELP_CENTER.COMMUNITY_MODERATION.ERROR')
    );
  } finally {
    busyId.value = null;
  }
}

const caseUrl = id => frontendURL(`accounts/${accountId.value}/tickets/${id}`);
const when = time => dynamicTime(time);
const isEditing = row => editingId.value === row.id;
const canApprove = row => row.status !== 'approved';
const canEdit = row => row.status !== 'discarded';
const canDiscard = row => row.status !== 'discarded';
const isFixes = computed(() => view.value === 'fixes');
const fixName = row =>
  t(`${I18N}.FIX.KEYS.${row.fix_key}`) === `${I18N}.FIX.KEYS.${row.fix_key}`
    ? row.fix_key
    : t(`${I18N}.FIX.KEYS.${row.fix_key}`);
const brief = value =>
  Object.entries(value || {})
    .map(([key, item]) => `${key}: ${JSON.stringify(item)}`)
    .join(' · ');
</script>

<template>
  <div class="flex flex-col" data-test="support-solutions">
    <div class="flex flex-wrap items-center gap-2 px-4 pt-3">
      <woot-button
        v-for="button in viewButtons"
        :key="button.key"
        size="small"
        :variant="view === button.key ? '' : 'smooth'"
        color-scheme="secondary"
        :data-test="`solutions-view-${button.key}`"
        @click="selectView(button.key)"
      >
        {{ button.label }} ({{ button.count }})
      </woot-button>
    </div>
    <p class="px-4 pt-2 mb-0 text-sm text-slate-600 dark:text-slate-300">
      {{ isFixes ? $t(`${I18N}.FIX.INTRO`) : $t(`${I18N}.INTRO`) }}
    </p>
    <p
      v-if="view === 'review'"
      class="px-4 py-2 mx-4 mt-2 mb-0 text-sm rounded-md text-amber-800 bg-amber-50 dark:bg-amber-900 dark:text-amber-100"
    >
      {{ $t(`${I18N}.REVIEW_HINT`) }}
    </p>
    <div
      v-if="loading && !rows.length"
      class="flex items-center justify-center px-4 py-6"
    >
      <Spinner />
    </div>
    <EmptyState v-else-if="!rows.length" :title="emptyTitle" />
    <template v-else-if="isFixes">
      <div
        v-for="row in rows"
        :key="row.id"
        class="px-4 py-4 border-b border-slate-50 dark:border-slate-800"
        :data-test="`fix-row-${row.id}`"
      >
        <div
          class="flex flex-wrap items-center gap-2 text-sm text-slate-500 dark:text-slate-400"
        >
          <span
            class="px-2 py-0.5 rounded-md bg-slate-100 text-slate-700 dark:bg-slate-700 dark:text-slate-100"
          >
            {{ row.source }}
          </span>
          <span>{{ when(row.created_at) }}</span>
          <span v-if="row.user">
            {{ $t(`${I18N}.FIX.BY`, { name: row.user }) }}
          </span>
          <span v-if="row.account">
            {{ $t(`${I18N}.FIX.ACCOUNT`, { name: row.account }) }}
          </span>
          <span v-if="row.undone_at" class="text-amber-700 dark:text-amber-300">
            {{ $t(`${I18N}.FIX.UNDONE`, { time: when(row.undone_at) }) }}
          </span>
        </div>
        <p
          class="mt-2 mb-0 text-base font-medium text-slate-800 dark:text-slate-100"
        >
          {{ fixName(row) }}
        </p>
        <p class="mt-1 mb-0 text-xs text-slate-600 dark:text-slate-300">
          {{ $t(`${I18N}.FIX.BEFORE`) }}: {{ brief(row.before) }}
        </p>
        <p class="mt-1 mb-0 text-xs text-slate-600 dark:text-slate-300">
          {{ $t(`${I18N}.FIX.AFTER`) }}: {{ brief(row.after) }}
        </p>
        <p
          v-if="row.finding_code"
          class="mt-1 mb-0 text-xs text-slate-500 dark:text-slate-400"
        >
          {{ $t(`${I18N}.FIX.CODE`) }}: {{ row.finding_code }}
        </p>
      </div>
      <TableFooter
        :current-page="page"
        :total-count="total"
        :page-size="perPage"
        @pageChange="onPageChange"
      />
    </template>
    <template v-else>
      <div
        v-for="row in rows"
        :key="row.id"
        class="px-4 py-4 border-b border-slate-50 dark:border-slate-800"
        :data-test="`solution-row-${row.id}`"
      >
        <div
          class="flex flex-wrap items-center gap-2 text-sm text-slate-500 dark:text-slate-400"
        >
          <span
            class="px-2 py-0.5 rounded-md bg-slate-100 text-slate-700 dark:bg-slate-700 dark:text-slate-100"
          >
            {{ $t(`${I18N}.SOURCE.${row.source}`) }}
          </span>
          <span>{{ $t(`${I18N}.TOPIC`) }}: {{ row.topic }}</span>
          <span class="text-green-700 dark:text-green-300">
            {{ $t(`${I18N}.WORKED`, { count: row.worked }) }}
          </span>
          <span class="text-red-600 dark:text-red-300">
            {{ $t(`${I18N}.FAILED`, { count: row.failed }) }}
          </span>
          <span>{{ $t(`${I18N}.COMPANIES`, { count: row.companies }) }}</span>
          <span v-if="row.last_suggested_at">
            {{
              $t(`${I18N}.LAST_SUGGESTED`, {
                time: when(row.last_suggested_at),
              })
            }}
          </span>
          <span v-if="row.reviewed_by">
            {{ $t(`${I18N}.REVIEWED_BY`, { name: row.reviewed_by }) }}
          </span>
        </div>

        <template v-if="isEditing(row)">
          <woot-input
            v-model="draft.title"
            class="w-full mt-2"
            :label="$t(`${I18N}.TITLE_FIELD`)"
          />
          <label>
            {{ $t(`${I18N}.STEPS`) }}
            <textarea v-model="draft.steps" rows="4" type="text" />
          </label>
        </template>
        <template v-else>
          <p
            class="mt-2 mb-0 text-base font-medium text-slate-800 dark:text-slate-100"
          >
            {{ row.title }}
          </p>
          <p
            class="mt-1 mb-0 text-sm whitespace-pre-line text-slate-700 dark:text-slate-200"
          >
            {{ row.steps }}
          </p>
        </template>

        <p
          v-if="row.problem"
          class="mt-2 mb-0 pl-3 text-sm border-l-2 border-slate-100 dark:border-slate-700 text-slate-600 dark:text-slate-300"
        >
          <span class="font-medium text-slate-500">
            {{ $t(`${I18N}.PROBLEM`) }}
          </span>
          {{ row.problem }}
          <router-link
            v-if="row.case_ticket_id"
            :to="caseUrl(row.case_ticket_id)"
            class="ml-2 font-medium text-woot-600 hover:underline"
          >
            {{ $t(`${I18N}.CASE`) }} #{{ row.case_ticket_id }}
          </router-link>
        </p>
        <p
          v-if="row.codes.length"
          class="mt-1 mb-0 text-xs text-slate-500 dark:text-slate-400"
        >
          {{ $t(`${I18N}.CODES`) }}: {{ row.codes.join(', ') }}
        </p>

        <div class="flex flex-wrap gap-2 mt-3">
          <template v-if="isEditing(row)">
            <woot-button
              size="small"
              :is-loading="busyId === row.id"
              data-test="solution-save"
              @click="
                decide(row, row.status === 'approved' ? 'save' : 'approve')
              "
            >
              {{
                row.status === 'approved'
                  ? $t(`${I18N}.ACTIONS.SAVE`)
                  : $t(`${I18N}.ACTIONS.APPROVE`)
              }}
            </woot-button>
            <woot-button
              size="small"
              variant="clear"
              color-scheme="secondary"
              @click="editingId = null"
            >
              {{ $t(`${I18N}.ACTIONS.CANCEL`) }}
            </woot-button>
          </template>
          <template v-else>
            <woot-button
              v-if="canApprove(row)"
              size="small"
              color-scheme="primary"
              :is-loading="busyId === row.id"
              data-test="solution-approve"
              @click="decide(row, 'approve')"
            >
              {{
                row.status === 'pending'
                  ? $t(`${I18N}.ACTIONS.APPROVE`)
                  : $t(`${I18N}.ACTIONS.APPROVE_AGAIN`)
              }}
            </woot-button>
            <woot-button
              v-if="canEdit(row)"
              size="small"
              variant="smooth"
              color-scheme="secondary"
              data-test="solution-edit"
              @click="startEdit(row)"
            >
              {{ $t(`${I18N}.ACTIONS.EDIT`) }}
            </woot-button>
            <woot-button
              v-if="canDiscard(row)"
              size="small"
              variant="smooth"
              color-scheme="alert"
              :is-loading="busyId === row.id"
              data-test="solution-discard"
              @click="decide(row, 'discard')"
            >
              {{ $t(`${I18N}.ACTIONS.DISCARD`) }}
            </woot-button>
          </template>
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
