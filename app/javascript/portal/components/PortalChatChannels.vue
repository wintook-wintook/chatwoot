<script>
// Dali Soporte por canales · C1 (docs/dali_soporte_canales_plan.md §3): debajo del historial, saca el código para vincular tu
// WhatsApp o Telegram y muestra los que ya están, con «Desvincular». Si el servidor no lo ofrece y no hay ninguno, no sale.
import CommunityAPI from '../api/community';

const POLL = 5000;

export default {
  props: {
    portalSlug: { type: String, required: true },
    t: { type: Function, required: true },
    agentName: { type: String, default: '' },
  },
  data() {
    return {
      enabled: false,
      links: [],
      open: false,
      code: '',
      minutes: 0,
      targets: [],
      copied: false,
      busy: false,
      asking: null,
      error: '',
    };
  },
  computed: {
    title() {
      return this.t('chat_channels_title').replace(
        '%{name}',
        () => this.agentName
      );
    },
    sendText() {
      return this.t('chat_channels_send').replace('%{minutes}', this.minutes);
    },
  },
  mounted() {
    this.load();
  },
  beforeDestroy() {
    this.gone = true;
    clearTimeout(this.timer);
  },
  methods: {
    async load() {
      try {
        const { data } = await CommunityAPI.chatChannels(this.portalSlug);
        this.enabled = data.enabled;
        this.links = data.links;
      } catch (e) {
        // Sin conexión no se ofrece; el chat sigue igual.
      }
    },
    async getCode() {
      this.busy = true;
      this.error = '';
      this.copied = false;
      try {
        const { data } = await CommunityAPI.channelCode(this.portalSlug);
        this.code = data.code;
        this.minutes = data.minutes;
        this.targets = data.targets || [];
        this.expiresAt = Date.now() + data.minutes * 60 * 1000;
        this.newest = Math.max(0, ...this.links.map(link => link.id));
        this.wait();
      } catch (e) {
        const status = e && e.response && e.response.status;
        this.error = this.t(
          status === 429 ? 'chat_channels_too_many' : 'chat_channels_error'
        );
      } finally {
        this.busy = false;
      }
    },
    // Mientras el código sirve, se ve si ya lo mandó: aparece el canal y se quita el código.
    wait() {
      clearTimeout(this.timer);
      this.timer = setTimeout(async () => {
        await this.load();
        const linked = this.links.some(link => link.id > this.newest);
        if (linked || Date.now() > this.expiresAt) this.code = '';
        else if (!this.gone) this.wait();
      }, POLL);
    },
    async copy() {
      try {
        await navigator.clipboard.writeText(this.code);
        this.copied = true;
      } catch (e) {
        this.copied = false;
      }
    },
    async unlink(link) {
      this.error = '';
      try {
        await CommunityAPI.unlinkChannel(this.portalSlug, link.id);
        this.links = this.links.filter(item => item.id !== link.id);
        this.asking = null;
      } catch (e) {
        this.error = this.t('chat_channels_error');
      }
    },
  },
};
</script>

<template>
  <div
    v-if="enabled || links.length"
    class="px-4 py-3 text-sm border-t border-solid border-slate-100 text-slate-700 dark:border-slate-800 dark:text-slate-200"
    data-test="portal-chat-channels"
  >
    <button
      type="button"
      class="w-full font-medium text-left"
      :aria-expanded="open ? 'true' : 'false'"
      data-test="portal-chat-channels-toggle"
      @click="open = !open"
    >
      {{ title }}
    </button>
    <div v-if="open" class="mt-2 space-y-3">
      <div
        v-for="link in links"
        :key="link.id"
        data-test="portal-chat-channels-link"
      >
        <p class="mb-0 truncate">{{ link.channel }} {{ link.who }}</p>
        <div v-if="asking === link.id" class="text-xs">
          <p class="mb-1">{{ t('chat_channels_unlink_ask') }}</p>
          <button
            type="button"
            class="mr-3 font-medium text-red-600 underline dark:text-red-400"
            data-test="portal-chat-channels-unlink-yes"
            @click="unlink(link)"
          >
            {{ t('chat_channels_unlink_yes') }}
          </button>
          <button type="button" class="underline" @click="asking = null">
            {{ t('chat_history_cancel') }}
          </button>
        </div>
        <button
          v-else
          type="button"
          class="text-xs underline"
          data-test="portal-chat-channels-unlink"
          @click="asking = link.id"
        >
          {{ t('chat_channels_unlink') }}
        </button>
      </div>
      <template v-if="enabled">
        <div v-if="code">
          <p class="mb-1">{{ sendText }}</p>
          <p
            class="mb-1 font-mono text-base font-medium select-all"
            data-test="portal-chat-channels-code"
          >
            {{ code }}
          </p>
          <button type="button" class="text-xs underline" @click="copy">
            {{ t(copied ? 'chat_channels_copied' : 'chat_channels_copy') }}
          </button>
          <div v-if="targets.length" class="mt-2">
            <p class="mb-0">{{ t('chat_channels_to') }}</p>
            <p
              v-for="target in targets"
              :key="`${target.channel}-${target.name}`"
              class="mb-0 break-words"
              data-test="portal-chat-channels-target"
            >
              {{ target.channel }}:
              <a
                v-if="target.url"
                :href="target.url"
                target="_blank"
                rel="noopener noreferrer"
                class="font-medium underline"
                >{{ target.name }}</a
              >
              <span v-else class="font-medium">{{ target.name }}</span>
            </p>
          </div>
          <p class="mt-2 mb-0 text-xs text-slate-500 dark:text-slate-400">
            {{ t('chat_channels_warn') }}
          </p>
        </div>
        <template v-else>
          <p class="mb-0 text-xs text-slate-500 dark:text-slate-400">
            {{ t('chat_channels_help') }}
          </p>
          <button
            type="button"
            class="font-medium underline disabled:opacity-50"
            :disabled="busy"
            data-test="portal-chat-channels-get"
            @click="getCode"
          >
            {{ t('chat_channels_get') }}
          </button>
        </template>
      </template>
      <p v-if="error" class="mb-0 text-red-600 dark:text-red-400">
        {{ error }}
      </p>
    </div>
  </div>
</template>
