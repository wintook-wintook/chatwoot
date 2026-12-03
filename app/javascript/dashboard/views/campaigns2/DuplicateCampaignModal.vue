<!--
  Duplicar una campaña 2.0 eligiendo el canal de la copia (WhatsApp o correo) y su bandeja.
  La copia nace Guardada; lo del canal anterior queda guardado sin usarse y el asistente avisa qué falta
  (CHANNEL_SWITCH en CampaignWizard). Una campaña con lista subida solo puede salir por correo.
  Lo usan la lista (Campaigns.vue) y el detalle (CampaignResults.vue); emite done(copia) o close.
-->
<script>
import Motor2CampaignsAPI from 'dashboard/api/motor2Campaigns';

const isWhatsapp = inbox => /whatsapp/i.test(inbox?.channel_type || '');

export default {
  name: 'DuplicateCampaignModal',
  props: {
    campaignId: { type: [Number, String], required: true },
  },
  emits: ['close', 'done'],
  data() {
    return {
      campaign: null,
      inboxes: [],
      channel: 'whatsapp',
      inboxId: '',
      loading: true,
      busy: false,
      error: '',
    };
  },
  computed: {
    listOnly() {
      return this.campaign?.audience?.source?.type === 'list';
    },
    originalChannel() {
      return this.campaign?.channel || 'whatsapp';
    },
    channelInboxes() {
      return this.inboxes.filter(i =>
        this.channel === 'whatsapp'
          ? isWhatsapp(i)
          : i.channel_type === 'Channel::Email'
      );
    },
    switching() {
      return !!this.campaign && this.channel !== this.originalChannel;
    },
  },
  watch: {
    channel() {
      if (!this.channelInboxes.some(i => i.id === Number(this.inboxId)))
        this.inboxId = this.channelInboxes[0]?.id || '';
    },
  },
  async mounted() {
    try {
      const [{ data: campaign }, { data: options }] = await Promise.all([
        Motor2CampaignsAPI.show(this.campaignId),
        Motor2CampaignsAPI.formOptions(),
      ]);
      this.campaign = campaign;
      this.inboxes = options.inboxes || [];
      this.channel = campaign.channel || 'whatsapp';
      this.inboxId = campaign.inbox_id || this.channelInboxes[0]?.id || '';
    } catch (e) {
      this.error = this.$t('CAMPAIGNS2.DUPLICATE_MODAL.ERROR');
    } finally {
      this.loading = false;
    }
  },
  methods: {
    t(key) {
      return this.$t(`CAMPAIGNS2.DUPLICATE_MODAL.${key}`);
    },
    async confirm() {
      this.busy = true;
      this.error = '';
      try {
        const sameInbox =
          Number(this.inboxId) === Number(this.campaign.inbox_id);
        const { data } = await Motor2CampaignsAPI.duplicate(
          this.campaignId,
          sameInbox ? null : this.inboxId
        );
        this.$emit('done', data);
      } catch (e) {
        this.error = e?.response?.data?.error || this.t('ERROR');
      } finally {
        this.busy = false;
      }
    },
  },
};
</script>

<template>
  <woot-modal show :on-close="() => $emit('close')">
    <woot-modal-header
      :header-title="t('TITLE')"
      :header-content="t('ABOUT')"
    />
    <div class="flex flex-col gap-4 px-8 pb-6">
      <p v-if="loading" class="text-sm text-slate-500">
        {{ $t('CAMPAIGNS2.LOADING') }}
      </p>
      <template v-else-if="campaign">
        <div>
          <p
            class="mb-2 text-sm font-medium text-slate-700 dark:text-slate-200"
          >
            {{ t('CHANNEL') }}
          </p>
          <div class="flex gap-2">
            <button
              v-for="c in ['whatsapp', 'email']"
              :key="c"
              type="button"
              :disabled="c === 'whatsapp' && listOnly"
              class="flex-1 px-3 py-2 text-sm border rounded-lg disabled:opacity-40"
              :class="
                channel === c
                  ? 'border-woot-500 bg-woot-25 text-woot-700 dark:bg-woot-900/20 dark:text-woot-200'
                  : 'border-slate-200 dark:border-slate-700 text-slate-700 dark:text-slate-200'
              "
              @click="channel = c"
            >
              {{ t(c === 'whatsapp' ? 'WHATSAPP' : 'EMAIL') }}
              <span v-if="c === originalChannel" class="text-xs text-slate-500">
                · {{ t('SAME') }}
              </span>
            </button>
          </div>
          <p v-if="listOnly" class="mt-2 text-xs text-slate-500">
            {{ t('LIST_EMAIL_ONLY') }}
          </p>
        </div>
        <label class="text-sm">
          {{ t('INBOX') }}
          <select v-if="channelInboxes.length" v-model="inboxId">
            <option v-for="i in channelInboxes" :key="i.id" :value="i.id">
              {{ i.name }}
            </option>
          </select>
          <p v-else class="text-xs text-red-600">{{ t('NO_INBOX') }}</p>
        </label>
        <p
          v-if="switching"
          class="p-3 text-xs rounded-lg bg-amber-50 text-amber-800 dark:bg-amber-900/20 dark:text-amber-200"
        >
          {{ t(channel === 'email' ? 'SWITCH_EMAIL' : 'SWITCH_WHATSAPP') }}
        </p>
      </template>
      <p v-if="error" class="text-sm text-red-600">{{ error }}</p>
      <div class="flex justify-end gap-2">
        <woot-button variant="clear" @click="$emit('close')">
          {{ t('CANCEL') }}
        </woot-button>
        <woot-button
          icon="copy"
          :is-loading="busy"
          :is-disabled="loading || !campaign || !inboxId"
          @click="confirm"
        >
          {{ t('CONFIRM') }}
        </woot-button>
      </div>
    </div>
  </woot-modal>
</template>
