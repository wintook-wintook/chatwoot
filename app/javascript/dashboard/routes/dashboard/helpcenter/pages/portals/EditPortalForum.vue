<script setup>
// Artículos traídos del foro (docs/foro_a_centro_ayuda_plan.md F0): de dónde se traen, qué categorías y cómo llegan.
// «Probar conexión» lee las categorías del foro; las palomeadas se ligan a una categoría del portal o se crean al
// traerlas (F3). «Traer ahora» y el resumen de la última vez llegan en F4.
import SettingsLayout from 'dashboard/routes/dashboard/helpcenter/components/Layout/SettingsLayout.vue';
import PortalForumAPI from 'dashboard/api/helpCenter/portalForum';
import { useAlert } from 'dashboard/composables';
import { useStoreGetters, useStore } from 'dashboard/composables/store';
import { useRoute } from 'dashboard/composables/route';
import { useI18n } from 'dashboard/composables/useI18n';
import { computed, onBeforeUnmount, onMounted, reactive, ref } from 'vue';

const getters = useStoreGetters();
const store = useStore();
const route = useRoute();
const { t } = useI18n();

const STATUSES = ['published', 'draft'];
// «Traer ahora» corre en segundo plano (F4): mientras corre se pregunta el estado cada 5 s (solo el estado: no se
// tocan los campos que se estén editando).
const POLL_MS = 5000;
// En el detalle solo se enseña lo que pide atención.
const DETAIL_ACTIONS = ['skipped', 'failed', 'archived'];
const DETAILS_SHOWN = 50;
const agents = getters['agents/getAgents'];

const loading = ref(true);
const saving = ref(false);
const testing = ref(false);
const available = ref(false);
const apiKeySet = ref(false);
const lastRun = ref(null);
const running = ref(false);
const starting = ref(false);
// «Traer ahora» usa lo GUARDADO: se habilita si ya hay categorías guardadas.
const hasSavedCategories = ref(false);
let pollTimer = null;

function stopPolling() {
  if (pollTimer) clearTimeout(pollTimer);
  pollTimer = null;
}

async function poll() {
  try {
    const { data } = await PortalForumAPI.get(route.params.portalSlug);
    // eslint-disable-next-line no-use-before-define
    applyStatus(data);
  } catch (e) {
    pollTimer = setTimeout(poll, POLL_MS);
  }
}

function applyStatus(data) {
  lastRun.value = data.last_run || null;
  running.value = data.running === true;
  stopPolling();
  if (running.value) pollTimer = setTimeout(poll, POLL_MS);
}
const portalCategories = ref([]);
// Categorías del foro: las que regresa «Probar conexión», o las guardadas si aún no se prueba.
const forumCategories = ref([]);
const testError = ref('');

const form = reactive({
  url: '',
  api_username: 'system',
  api_key: '',
  clear_api_key: false,
  status: 'published',
  author_id: null,
  nightly: false,
});
// forum_id → { selected, category_id } (category_id null = crearla al traer). Es un ref que se reemplaza
// completo: en Vue 2.7 las llaves nuevas de un objeto reactivo no se detectan.
const choices = ref({});

// Asegura una opción por categoría del foro, sin perder lo ya elegido.
function ensureChoices(categories, saved = []) {
  const next = { ...choices.value };
  saved.forEach(entry => {
    next[entry.forum_id] = {
      selected: true,
      category_id: entry.category_id || null,
    };
  });
  categories.forEach(category => {
    if (!next[category.id])
      next[category.id] = { selected: false, category_id: null };
  });
  choices.value = next;
}

function applyForum(data) {
  const forum = data.forum || {};
  available.value = data.available === true;
  apiKeySet.value = forum.api_key_set === true;
  applyStatus(data);
  hasSavedCategories.value = (forum.categories || []).length > 0;
  portalCategories.value = data.portal_categories || [];
  form.url = forum.url || '';
  form.api_username = forum.api_username || 'system';
  form.api_key = '';
  form.clear_api_key = false;
  form.status = forum.status || 'published';
  form.author_id = forum.author_id || null;
  form.nightly = forum.nightly === true;
  const saved = forum.categories || [];
  if (!forumCategories.value.length) {
    forumCategories.value = saved.map(entry => ({
      id: entry.forum_id,
      name: entry.name,
      topic_count: null,
      private: false,
    }));
  }
  ensureChoices(forumCategories.value, saved);
}

async function load() {
  loading.value = true;
  try {
    const { data } = await PortalForumAPI.get(route.params.portalSlug);
    applyForum(data);
  } catch (e) {
    useAlert(t('HELP_CENTER.PORTAL.EDIT.FORUM.LOAD_ERROR'));
  } finally {
    loading.value = false;
  }
}

onBeforeUnmount(stopPolling);
onMounted(() => {
  store.dispatch('agents/get');
  load();
});

async function testConnection() {
  testing.value = true;
  testError.value = '';
  try {
    const { data } = await PortalForumAPI.test(route.params.portalSlug, {
      url: form.url,
      apiKey: form.api_key,
      apiUsername: form.api_username,
    });
    const categories = data.categories || [];
    ensureChoices(categories);
    forumCategories.value = categories;
  } catch (error) {
    const body = error && error.response && error.response.data;
    testError.value =
      (body && body.error) || t('HELP_CENTER.PORTAL.EDIT.FORUM.TEST_ERROR');
  } finally {
    testing.value = false;
  }
}

const selectedCategories = computed(() =>
  forumCategories.value
    .filter(category => choices.value[category.id].selected)
    .map(category => ({
      forum_id: category.id,
      name: category.name,
      category_id: choices.value[category.id].category_id,
    }))
);

const hasCategories = computed(() => forumCategories.value.length > 0);
const lastRunText = computed(() => {
  if (running.value) return t('HELP_CENTER.PORTAL.EDIT.FORUM.RUNNING');
  if (!lastRun.value) return t('HELP_CENTER.PORTAL.EDIT.FORUM.NEVER');
  const at = lastRun.value.at
    ? new Date(lastRun.value.at).toLocaleString()
    : '';
  return t('HELP_CENTER.PORTAL.EDIT.FORUM.LAST_RUN', { ...lastRun.value, at });
});
const runErrors = computed(() => (lastRun.value && lastRun.value.errors) || []);
const imageFailures = computed(
  () => (lastRun.value && lastRun.value.image_failures) || 0
);
const attentionDetails = computed(() =>
  ((lastRun.value && lastRun.value.details) || [])
    .filter(detail => DETAIL_ACTIONS.includes(detail.action))
    .slice(0, DETAILS_SHOWN)
);
const skippedIds = computed(() =>
  attentionDetails.value
    .filter(detail => detail.action === 'skipped')
    .map(detail => detail.topic_id)
);

function topicUrl(detail) {
  return `${form.url}/t/${detail.topic_id}`;
}

function actionLabel(detail) {
  return t(`HELP_CENTER.PORTAL.EDIT.FORUM.ACTION_${detail.action}`);
}

async function runImport(forceTopicIds = []) {
  starting.value = true;
  try {
    const { data } = await PortalForumAPI.run(
      route.params.portalSlug,
      forceTopicIds
    );
    applyStatus(data);
    useAlert(t('HELP_CENTER.PORTAL.EDIT.FORUM.RUN_STARTED'));
  } catch (error) {
    const body = error && error.response && error.response.data;
    useAlert(
      (body && body.error) || t('HELP_CENTER.PORTAL.EDIT.FORUM.RUN_ERROR')
    );
  } finally {
    starting.value = false;
  }
}

function countLabel(category) {
  if (category.topic_count === null || category.topic_count === undefined)
    return '';
  return t('HELP_CENTER.PORTAL.EDIT.FORUM.TOPICS', {
    n: category.topic_count,
  });
}

async function save() {
  if (selectedCategories.value.length && !form.author_id) {
    useAlert(t('HELP_CENTER.PORTAL.EDIT.FORUM.NEEDS_AUTHOR'));
    return;
  }
  saving.value = true;
  try {
    const { data } = await PortalForumAPI.save(route.params.portalSlug, {
      ...form,
      categories: selectedCategories.value,
    });
    applyForum(data);
    useAlert(t('HELP_CENTER.PORTAL.EDIT.FORUM.SAVED'));
  } catch (error) {
    const body = error && error.response && error.response.data;
    useAlert((body && body.error) || t('HELP_CENTER.PORTAL.EDIT.FORUM.ERROR'));
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <SettingsLayout :title="$t('HELP_CENTER.PORTAL.EDIT.FORUM.TITLE')">
    <p class="mb-4 text-sm text-slate-600 dark:text-slate-300">
      {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.INTRO') }}
    </p>

    <p
      v-if="!loading && !available"
      class="text-sm text-red-600 dark:text-red-400"
      data-test="forum-unavailable"
    >
      {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.ONLY_DALI') }}
    </p>

    <div
      v-else-if="!loading"
      class="flex flex-col gap-4 mb-4 text-sm"
      data-test="forum-form"
    >
      <div
        class="grid grid-cols-[10rem_minmax(0,28rem)] items-center gap-x-3 gap-y-2"
      >
        <label for="forum-url" class="mb-0 font-medium">
          {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.URL') }}
        </label>
        <input
          id="forum-url"
          v-model.trim="form.url"
          type="url"
          class="mb-0"
          :placeholder="$t('HELP_CENTER.PORTAL.EDIT.FORUM.URL_PLACEHOLDER')"
          data-test="forum-url"
        />

        <label for="forum-api-username" class="mb-0 font-medium">
          {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.API_USERNAME') }}
        </label>
        <input
          id="forum-api-username"
          v-model.trim="form.api_username"
          type="text"
          class="mb-0"
          data-test="forum-api-username"
        />

        <label for="forum-api-key" class="mb-0 font-medium">
          {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.API_KEY') }}
        </label>
        <div class="flex items-center gap-3">
          <input
            id="forum-api-key"
            v-model.trim="form.api_key"
            type="password"
            autocomplete="new-password"
            class="flex-1 mb-0"
            :placeholder="
              apiKeySet
                ? $t('HELP_CENTER.PORTAL.EDIT.FORUM.API_KEY_SAVED')
                : $t('HELP_CENTER.PORTAL.EDIT.FORUM.API_KEY_OPTIONAL')
            "
            data-test="forum-api-key"
          />
          <label v-if="apiKeySet" class="flex items-center gap-1 mb-0">
            <input v-model="form.clear_api_key" type="checkbox" />
            {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.API_KEY_CLEAR') }}
          </label>
        </div>
      </div>

      <div class="flex items-center gap-3">
        <woot-button
          variant="smooth"
          size="small"
          :is-loading="testing"
          :is-disabled="!form.url"
          data-test="forum-test"
          @click="testConnection"
        >
          {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.TEST') }}
        </woot-button>
        <span
          v-if="testError"
          class="text-red-600 dark:text-red-400"
          data-test="forum-test-error"
        >
          {{ testError }}
        </span>
      </div>

      <div v-if="hasCategories" class="flex flex-col gap-2">
        <span class="font-medium">
          {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.CATEGORIES') }}
        </span>
        <span class="text-xs text-slate-600 dark:text-slate-400">
          {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.CATEGORIES_HELP') }}
        </span>
        <div
          v-for="category in forumCategories"
          :key="category.id"
          class="flex items-center gap-3"
          :data-test="`forum-category-${category.id}`"
        >
          <label class="flex items-center w-72 gap-2 mb-0">
            <input v-model="choices[category.id].selected" type="checkbox" />
            <span>{{ category.name }}</span>
            <span class="text-xs text-slate-500">{{
              countLabel(category)
            }}</span>
            <span v-if="category.private" class="text-xs text-amber-600">
              {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.PRIVATE') }}
            </span>
          </label>
          <select
            v-if="choices[category.id].selected"
            v-model="choices[category.id].category_id"
            class="mb-0 w-60"
          >
            <option :value="null">
              {{
                $t('HELP_CENTER.PORTAL.EDIT.FORUM.CREATE_CATEGORY', {
                  name: category.name,
                })
              }}
            </option>
            <option
              v-for="target in portalCategories"
              :key="target.id"
              :value="target.id"
            >
              {{ target.name }}
            </option>
          </select>
        </div>
      </div>

      <div
        class="grid grid-cols-[10rem_minmax(0,28rem)] items-center gap-x-3 gap-y-2"
      >
        <span class="font-medium">
          {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.STATUS') }}
        </span>
        <div class="flex gap-4">
          <label
            v-for="status in STATUSES"
            :key="status"
            class="flex items-center gap-2 mb-0"
          >
            <input
              v-model="form.status"
              type="radio"
              :value="status"
              :data-test="`forum-status-${status}`"
            />
            {{ $t(`HELP_CENTER.PORTAL.EDIT.FORUM.STATUS_${status}`) }}
          </label>
        </div>

        <label for="forum-author" class="mb-0 font-medium">
          {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.AUTHOR') }}
        </label>
        <select
          id="forum-author"
          v-model="form.author_id"
          class="mb-0"
          data-test="forum-author"
        >
          <option :value="null" disabled>
            {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.AUTHOR_PLACEHOLDER') }}
          </option>
          <option v-for="agent in agents" :key="agent.id" :value="agent.id">
            {{ agent.name }}
          </option>
        </select>
      </div>

      <label class="flex items-start gap-2 mb-0">
        <input
          v-model="form.nightly"
          type="checkbox"
          class="mt-1"
          data-test="forum-nightly"
        />
        <span>
          <span class="block font-medium">
            {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.NIGHTLY') }}
          </span>
          <span class="block text-xs text-slate-600 dark:text-slate-400">
            {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.NIGHTLY_HELP') }}
          </span>
        </span>
      </label>

      <div class="flex flex-col gap-2" data-test="forum-run">
        <div class="flex items-center gap-3">
          <woot-button
            size="small"
            :is-loading="starting || running"
            :is-disabled="running || !hasSavedCategories"
            data-test="forum-run-now"
            @click="runImport()"
          >
            {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.RUN_NOW') }}
          </woot-button>
          <span
            class="text-slate-600 dark:text-slate-300"
            data-test="forum-last-run"
          >
            {{ lastRunText }}
          </span>
        </div>
        <span class="text-xs text-slate-600 dark:text-slate-400">
          {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.RUN_HELP') }}
        </span>
        <p
          v-for="message in runErrors"
          :key="message"
          class="mb-0 text-red-600 dark:text-red-400"
          data-test="forum-run-error"
        >
          {{ message }}
        </p>
        <p
          v-if="imageFailures"
          class="mb-0 text-amber-700 dark:text-amber-400"
          data-test="forum-image-failures"
        >
          {{
            $t('HELP_CENTER.PORTAL.EDIT.FORUM.IMAGE_FAILURES', {
              n: imageFailures,
            })
          }}
        </p>
        <div v-if="attentionDetails.length" class="flex flex-col gap-1">
          <div class="flex items-center gap-3">
            <span class="font-medium">
              {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.DETAILS') }}
            </span>
            <woot-button
              v-if="skippedIds.length"
              size="tiny"
              variant="smooth"
              :is-disabled="running"
              data-test="forum-force-all"
              @click="runImport(skippedIds)"
            >
              {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.FORCE_ALL') }}
            </woot-button>
          </div>
          <div
            v-for="detail in attentionDetails"
            :key="`${detail.action}-${detail.topic_id}`"
            class="flex items-center gap-2"
            :data-test="`forum-detail-${detail.topic_id}`"
          >
            <span class="w-24 text-xs font-medium uppercase text-slate-500">
              {{ actionLabel(detail) }}
            </span>
            <a
              :href="topicUrl(detail)"
              target="_blank"
              rel="noopener noreferrer"
              class="text-woot-600 hover:underline"
            >
              {{ detail.title }}
            </a>
            <span v-if="detail.message" class="text-xs text-slate-500">
              {{ detail.message }}
            </span>
            <woot-button
              v-if="detail.action === 'skipped'"
              size="tiny"
              variant="link"
              :is-disabled="running"
              @click="runImport([detail.topic_id])"
            >
              {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.FORCE') }}
            </woot-button>
          </div>
        </div>
      </div>
    </div>

    <template #footer-right>
      <woot-button
        :is-loading="saving"
        :is-disabled="loading || !available"
        data-test="forum-save"
        @click="save"
      >
        {{ $t('HELP_CENTER.PORTAL.EDIT.FORUM.SAVE') }}
      </woot-button>
    </template>
  </SettingsLayout>
</template>
