<script setup>
// Centro de ayuda · Comunidad (docs/centro_ayuda_comunidad_plan.md F0): lo que el portal prende. Todo viene apagado.
import SettingsLayout from 'dashboard/routes/dashboard/helpcenter/components/Layout/SettingsLayout.vue';
import { useAlert } from 'dashboard/composables';
import { useStoreGetters, useStore } from 'dashboard/composables/store';
import { useRoute } from 'dashboard/composables/route';
import { useI18n } from 'dashboard/composables/useI18n';
import { computed, reactive, watch } from 'vue';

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

const MODERATIONS = ['before', 'after'];
const RETRY_OPTIONS = [0, 1, 2, 3];
const form = reactive({
  comments: false,
  chat: false,
  dali_learns: false,
  moderation: 'before',
  chat_retries: 1,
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
}
watch(portal, load, { immediate: true });

const chatLocked = computed(() => !chatAvailable.value && !form.chat);

async function save() {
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

    <div v-if="portal" class="flex flex-col gap-4 mb-4">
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
        <label for="community-chat-retries" class="mb-0 text-sm font-medium">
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
