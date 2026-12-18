<script>
// Liga de prueba de un agente (2026-12-18): crear una liga para que un prospecto platique con el agente sin canal, con
// los días de vigencia que se escogen al compartir; copiarla, su QR, mandarla por WhatsApp, alargarla o apagarla.
import QRCode from 'qrcode';
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { frontendURL } from 'dashboard/helper/URLHelper';
import AgentDemoLinksAPI from 'dashboard/api/agentDemoLinks';

const T = 'AGENT_DEMOS';

export default {
  props: {
    show: { type: Boolean, default: false },
    agentId: { type: Number, required: true },
    agentName: { type: String, default: '' },
  },
  emits: ['close'],
  data() {
    return {
      links: [],
      inboxId: null,
      loading: false,
      saving: false,
      days: 7,
      name: '',
      maxMessages: 40,
      qr: {},
      extendDays: {},
    };
  },
  computed: {
    conversationsPath() {
      if (!this.inboxId) return '';
      const accountId = this.$route.params.accountId;
      return frontendURL(`accounts/${accountId}/inbox/${this.inboxId}`);
    },
  },
  watch: {
    show: {
      immediate: true,
      handler(value) {
        if (value) this.load();
      },
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    errorOf(e) {
      const message = e.response && e.response.data && e.response.data.error;
      return message || this.t('ERROR');
    },
    async load() {
      this.loading = true;
      try {
        const { data } = await AgentDemoLinksAPI.list(this.agentId);
        this.links = data.links || [];
        this.inboxId = data.inbox_id;
        if (data.default_days) this.days = data.default_days;
      } finally {
        this.loading = false;
      }
    },
    async create() {
      this.saving = true;
      try {
        const { data } = await AgentDemoLinksAPI.create({
          agent_id: this.agentId,
          days: this.days,
          name: this.name,
          max_messages: this.maxMessages,
        });
        this.links = [data.link, ...this.links];
        this.name = '';
        await this.copy(data.link);
        await this.load();
      } catch (e) {
        useAlert(this.errorOf(e));
      } finally {
        this.saving = false;
      }
    },
    async update(link, changes) {
      try {
        const { data } = await AgentDemoLinksAPI.update(link.id, changes);
        this.links = this.links.map(l => (l.id === link.id ? data.link : l));
        useAlert(this.t('SAVED'));
      } catch (e) {
        useAlert(this.errorOf(e));
      }
    },
    async copy(link) {
      await copyTextToClipboard(link.url);
      useAlert(this.t('COPIED'));
    },
    async toggleQr(link) {
      if (this.qr[link.id]) {
        this.$delete(this.qr, link.id);
        return;
      }
      this.$set(
        this.qr,
        link.id,
        await QRCode.toDataURL(link.url, { width: 240 })
      );
    },
    whatsappUrl(link) {
      const text = this.t('WHATSAPP_TEXT', {
        agent: this.agentName || link.agent_name,
        url: link.url,
      });
      return `https://wa.me/?text=${encodeURIComponent(text)}`;
    },
    date(value) {
      return new Date(value).toLocaleDateString(this.$i18n.locale);
    },
    status(link) {
      if (!link.active) return this.t('OFF');
      if (link.expired) return this.t('EXPIRED');
      return this.t('UNTIL', { date: this.date(link.expires_at) });
    },
  },
};
</script>

<template>
  <woot-modal :show="show" size="medium" :on-close="() => $emit('close')">
    <woot-modal-header
      :header-title="t('TITLE')"
      :header-content="t('DESCRIPTION')"
    />
    <div class="flex flex-col gap-4 px-8 pb-8">
      <form
        class="grid items-end grid-cols-1 gap-3 p-3 rounded-lg md:grid-cols-[1fr_110px_110px_auto] bg-slate-25 dark:bg-slate-800"
        @submit.prevent="create"
      >
        <label class="text-sm">
          {{ t('NAME') }}
          <input
            v-model="name"
            type="text"
            maxlength="80"
            class="!mb-0"
            :placeholder="t('NAME_PLACEHOLDER')"
            data-test="demo-name"
          />
        </label>
        <label class="text-sm">
          {{ t('DAYS') }}
          <input
            v-model.number="days"
            type="number"
            min="1"
            max="365"
            class="!mb-0"
            data-test="demo-days"
          />
        </label>
        <label class="text-sm">
          {{ t('MAX_MESSAGES') }}
          <input
            v-model.number="maxMessages"
            type="number"
            min="5"
            max="200"
            class="!mb-0"
          />
        </label>
        <woot-button
          :is-loading="saving"
          :is-disabled="!days || saving"
          data-test="demo-create"
        >
          {{ t('CREATE') }}
        </woot-button>
      </form>
      <p class="m-0 text-xs text-slate-500">{{ t('HINT') }}</p>

      <woot-loading-state v-if="loading && !links.length" message="" />
      <p v-else-if="!links.length" class="m-0 text-sm text-slate-500">
        {{ t('EMPTY') }}
      </p>
      <div
        v-for="link in links"
        :key="link.id"
        class="flex flex-col gap-2 p-3 border rounded-lg border-slate-100 dark:border-slate-700"
        :data-test="`demo-link-${link.id}`"
      >
        <div class="flex flex-wrap items-center gap-2">
          <span class="font-medium">{{ link.name }}</span>
          <span
            class="px-2 py-0.5 text-xs rounded"
            :class="
              link.usable
                ? 'bg-green-50 text-green-800'
                : 'bg-slate-100 text-slate-600'
            "
          >
            {{ status(link) }}
          </span>
          <span class="text-xs text-slate-500">
            {{ t('STATS', { opens: link.opens, chats: link.chats }) }}
          </span>
        </div>
        <code class="text-xs break-all text-slate-600">{{ link.url }}</code>
        <div class="flex flex-wrap items-center gap-2">
          <woot-button size="tiny" variant="smooth" @click="copy(link)">
            {{ t('COPY') }}
          </woot-button>
          <a
            class="text-xs underline"
            :href="whatsappUrl(link)"
            target="_blank"
            rel="noopener noreferrer"
          >
            {{ t('WHATSAPP') }}
          </a>
          <button
            type="button"
            class="text-xs underline"
            @click="toggleQr(link)"
          >
            {{ t('QR') }}
          </button>
          <span class="flex items-center gap-1 text-xs">
            <input
              v-model.number="extendDays[link.id]"
              type="number"
              min="1"
              max="365"
              class="!mb-0 !h-7 w-16 text-xs"
              :placeholder="t('DAYS_SHORT')"
            />
            <woot-button
              size="tiny"
              variant="clear"
              :is-disabled="!extendDays[link.id]"
              @click="update(link, { days: extendDays[link.id], active: true })"
            >
              {{ t('EXTEND') }}
            </woot-button>
          </span>
          <woot-button
            size="tiny"
            variant="clear"
            :color-scheme="link.active ? 'alert' : 'primary'"
            :data-test="`demo-toggle-${link.id}`"
            @click="update(link, { active: !link.active })"
          >
            {{ link.active ? t('TURN_OFF') : t('TURN_ON') }}
          </woot-button>
        </div>
        <img
          v-if="qr[link.id]"
          :src="qr[link.id]"
          alt=""
          class="w-40 h-40 border rounded border-slate-100"
        />
      </div>
      <router-link
        v-if="conversationsPath && links.length"
        :to="conversationsPath"
        class="text-sm underline text-woot-600"
      >
        {{ t('SEE_CHATS') }}
      </router-link>
    </div>
  </woot-modal>
</template>
