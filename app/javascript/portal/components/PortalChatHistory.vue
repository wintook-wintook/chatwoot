<script>
// Soporte eficiente · E2 (docs/soporte_eficiente_plan.md §3 bis): las pláticas anteriores de quien pregunta, con buscador.
// Elegir una la abre y se puede seguir. `version` sube cuando la plática abierta cambió: se vuelve a cargar la lista.
import CommunityAPI from '../api/community';

const SEARCH_WAIT = 300;
const DAY = 24 * 60 * 60 * 1000;

export default {
  props: {
    portalSlug: { type: String, required: true },
    t: { type: Function, required: true },
    currentId: { type: Number, default: null },
    disabled: { type: Boolean, default: false },
    version: { type: Number, default: 0 },
  },
  data() {
    return {
      chats: [],
      more: false,
      page: 1,
      query: '',
      loaded: false,
      error: '',
      // { id, mode: 'rename' | 'remove' } de la plática que se está cambiando
      editing: null,
      title: '',
    };
  },
  computed: {
    groups() {
      const midnight = new Date().setHours(0, 0, 0, 0);
      const limits = [
        ['today', midnight],
        ['yesterday', midnight - DAY],
        ['week', midnight - 6 * DAY],
        ['older', -Infinity],
      ];
      return limits
        .map(([key, from], index) => {
          const until = index ? limits[index - 1][1] : Infinity;
          return {
            key,
            chats: this.chats.filter(chat => {
              const at = chat.last_message_at * 1000;
              return at >= from && at < until;
            }),
          };
        })
        .filter(group => group.chats.length);
    },
  },
  watch: {
    version() {
      this.load();
    },
    query() {
      clearTimeout(this.timer);
      this.timer = setTimeout(() => this.load(), SEARCH_WAIT);
    },
  },
  mounted() {
    this.load();
  },
  beforeDestroy() {
    clearTimeout(this.timer);
  },
  methods: {
    async load(page = 1) {
      // Si se busca otra cosa antes de que conteste, gana lo último.
      this.request = (this.request || 0) + 1;
      const request = this.request;
      try {
        const { data } = await CommunityAPI.chatHistory(this.portalSlug, {
          query: this.query.trim(),
          page,
        });
        if (request !== this.request) return;
        this.chats = page === 1 ? data.chats : [...this.chats, ...data.chats];
        this.more = data.more;
        this.page = page;
        this.error = '';
      } catch (e) {
        if (request === this.request) this.error = this.t('chat_history_error');
      } finally {
        this.loaded = true;
      }
    },
    isEditing(chat, mode) {
      return (
        !!this.editing &&
        this.editing.id === chat.id &&
        this.editing.mode === mode
      );
    },
    edit(chat, mode) {
      this.editing = { id: chat.id, mode };
      this.title = chat.title;
    },
    async rename(chat) {
      const title = this.title.trim();
      if (!title) return;
      try {
        const { data } = await CommunityAPI.renameChat(
          this.portalSlug,
          chat.id,
          title
        );
        chat.title = data.title;
        this.editing = null;
      } catch (e) {
        this.error = this.t('errors.generic');
      }
    },
    async remove(chat) {
      try {
        await CommunityAPI.hideChat(this.portalSlug, chat.id);
        this.chats = this.chats.filter(item => item.id !== chat.id);
        this.editing = null;
        this.$emit('removed', chat.id);
      } catch (e) {
        this.error = this.t('errors.generic');
      }
    },
    detail(chat) {
      return [
        chat.channel,
        chat.company_name,
        chat.has_case && this.t('chat_history_case'),
      ]
        .filter(Boolean)
        .join(' · ');
    },
  },
};
</script>

<template>
  <div class="flex flex-col flex-1 min-h-0" data-test="portal-chat-history">
    <div class="px-4 pt-4 pb-2">
      <input
        v-model="query"
        type="search"
        maxlength="100"
        :placeholder="t('chat_history_search')"
        :aria-label="t('chat_history_search')"
        class="w-full px-3 py-2 text-sm bg-white border border-solid rounded-lg outline-none border-slate-200 focus:border-slate-400 dark:border-slate-700 dark:bg-slate-900"
        data-test="portal-chat-history-search"
      />
    </div>
    <div class="flex-1 min-h-0 px-2 pb-4 overflow-y-auto">
      <p v-if="error" class="px-2 text-sm text-red-600 dark:text-red-400">
        {{ error }}
      </p>
      <p
        v-else-if="loaded && !chats.length"
        class="px-2 text-sm text-slate-500 dark:text-slate-400"
        data-test="portal-chat-history-empty"
      >
        {{ t(query.trim() ? 'chat_history_none' : 'chat_history_empty') }}
      </p>
      <div v-for="group in groups" :key="group.key" class="mb-3">
        <p
          class="px-2 mb-1 text-xs font-medium text-slate-500 dark:text-slate-400"
        >
          {{ t(`chat_history_${group.key}`) }}
        </p>
        <div
          v-for="chat in group.chats"
          :key="chat.id"
          class="rounded-lg group"
          :class="
            chat.id === currentId
              ? 'bg-slate-100 dark:bg-slate-800'
              : 'hover:bg-slate-50 dark:hover:bg-slate-800'
          "
          data-test="portal-chat-history-item"
        >
          <form
            v-if="isEditing(chat, 'rename')"
            class="p-2 text-sm text-slate-800 dark:text-slate-100"
            @submit.prevent="rename(chat)"
          >
            <input
              v-model="title"
              type="text"
              maxlength="80"
              :aria-label="t('chat_history_rename')"
              class="w-full px-2 py-1 bg-white border border-solid rounded-lg border-slate-200 dark:border-slate-700 dark:bg-slate-900"
              data-test="portal-chat-history-title"
            />
            <div class="flex gap-3 mt-2">
              <button type="submit" class="font-medium underline">
                {{ t('chat_history_save') }}
              </button>
              <button type="button" class="underline" @click="editing = null">
                {{ t('chat_history_cancel') }}
              </button>
            </div>
          </form>
          <div
            v-else-if="isEditing(chat, 'remove')"
            class="p-2 text-sm text-slate-800 dark:text-slate-100"
          >
            <p class="mb-2">{{ t('chat_history_remove_ask') }}</p>
            <div class="flex gap-3">
              <button
                type="button"
                class="font-medium text-red-600 underline dark:text-red-400"
                data-test="portal-chat-history-remove-yes"
                @click="remove(chat)"
              >
                {{ t('chat_history_yes') }}
              </button>
              <button type="button" class="underline" @click="editing = null">
                {{ t('chat_history_cancel') }}
              </button>
            </div>
          </div>
          <template v-else>
            <button
              type="button"
              class="block w-full px-2 pt-2 pb-1 text-left disabled:opacity-50"
              :disabled="disabled"
              :aria-current="chat.id === currentId ? 'true' : null"
              data-test="portal-chat-history-open"
              @click="$emit('open', chat.id)"
            >
              <span
                class="block text-sm truncate text-slate-800 dark:text-slate-100"
              >
                {{ chat.title }}
              </span>
              <span
                v-if="detail(chat)"
                class="block text-xs truncate text-slate-500 dark:text-slate-400"
              >
                {{ detail(chat) }}
              </span>
            </button>
            <div
              v-if="chat.id === currentId"
              class="flex gap-3 px-2 pb-2 text-xs text-slate-600 dark:text-slate-300"
            >
              <button
                type="button"
                class="underline"
                data-test="portal-chat-history-rename"
                @click="edit(chat, 'rename')"
              >
                {{ t('chat_history_rename') }}
              </button>
              <button
                type="button"
                class="underline"
                data-test="portal-chat-history-remove"
                @click="edit(chat, 'remove')"
              >
                {{ t('chat_history_remove') }}
              </button>
            </div>
          </template>
        </div>
      </div>
      <button
        v-if="more"
        type="button"
        class="px-2 text-sm underline text-slate-600 dark:text-slate-300"
        data-test="portal-chat-history-more"
        @click="load(page + 1)"
      >
        {{ t('chat_history_more') }}
      </button>
    </div>
  </div>
</template>
