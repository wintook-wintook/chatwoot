<!--
  Fallas conocidas (docs/dali_fallas_conocidas_plan.md K5): el recuadro «Falla
  nuestra» de un caso, solo en la cuenta de Kontrolya. Aquí se confirma la falla
  con qué hacer mientras (lo dice Dali) y se avisa que ya quedó. Cerrar el caso
  no avisa. Tras cada cambio emite `changed` para recargar las notas.
-->
<script>
import CaseFaultsAPI from 'dashboard/api/caseFaults';

const STATE_COLORS = {
  registered: 'secondary',
  confirmed: 'warning',
  returned: 'alert',
  fixed: 'success',
};

export default {
  name: 'CaseFaultPanel',
  props: {
    ticketId: { type: [Number, String], required: true },
  },
  data() {
    return {
      fault: null,
      workaround: '',
      text: '',
      published: false,
      busy: '',
    };
  },
  computed: {
    stateColor() {
      return STATE_COLORS[this.fault.state];
    },
    isFixed() {
      return this.fault.state === 'fixed';
    },
    canConfirm() {
      return (
        !this.fault.confirmed ||
        this.workaround.trim() !== this.fault.workaround
      );
    },
    canSend() {
      return this.published && !!this.text.trim() && this.fault.pending > 0;
    },
    fixedOn() {
      return this.fault.fixed_at
        ? new Date(this.fault.fixed_at).toLocaleDateString()
        : '';
    },
  },
  watch: {
    ticketId: { immediate: true, handler: 'load' },
  },
  methods: {
    t(key, params) {
      return this.$t(`CASE_TICKETS.FAULT.${key}`, params);
    },
    tc(key, count) {
      return this.$tc(`CASE_TICKETS.FAULT.${key}`, count, { count });
    },
    async load() {
      const ticketId = this.ticketId;
      this.fault = null;
      try {
        const { data } = await CaseFaultsAPI.get(ticketId);
        if (ticketId === this.ticketId) this.show(data);
      } catch (e) {
        // Sin el recuadro, el resto del caso se usa igual.
      }
    },
    show(data) {
      this.fault = data.available ? data : null;
      this.workaround = data.workaround || '';
      this.text = data.suggested_text || '';
      this.published = false;
    },
    async confirm() {
      await this.run('confirm', async ticketId => {
        const { data } = await CaseFaultsAPI.confirm(ticketId, this.workaround);
        // El aviso que ya se estaba escribiendo no se pierde.
        this.fault = data;
        this.workaround = data.workaround;
        return this.t('CONFIRMED');
      });
    },
    async sendNotice() {
      if (!this.canSend) return;
      await this.run('notice', async ticketId => {
        const { data } = await CaseFaultsAPI.sendNotice(ticketId, {
          text: this.text,
          published: this.published,
        });
        this.show(data);
        return this.tc('SENT', data.sent);
      });
    },
    async run(action, call) {
      if (this.busy) return;
      this.busy = action;
      try {
        this.toast(await call(this.ticketId));
        this.$emit('changed');
      } catch (e) {
        this.toast(e.response?.data?.error || this.t('ERROR'));
      } finally {
        this.busy = '';
      }
    },
    toast(message) {
      this.$emitter.emit('newToastMessage', { message });
    },
  },
};
</script>

<template>
  <div
    v-if="fault"
    class="flex-shrink-0 p-4 bg-white border rounded-lg dark:bg-slate-800 border-slate-75 dark:border-slate-700"
    data-test="case-fault"
  >
    <div class="flex flex-wrap items-center gap-2">
      <h3
        class="m-0 text-base font-semibold text-slate-800 dark:text-slate-100"
      >
        {{ t('TITLE') }}
      </h3>
      <woot-label
        small
        class="!mb-0"
        :title="t(`STATES.${fault.state}`, { date: fixedOn })"
        :color-scheme="stateColor"
      />
      <span class="text-sm text-slate-600 dark:text-slate-300">
        {{ tc('PEOPLE', fault.people) }}
      </span>
      <span
        v-if="fault.unreachable"
        v-tooltip.bottom="t('UNREACHABLE_HINT')"
        class="text-sm text-slate-500 dark:text-slate-400"
      >
        · {{ tc('UNREACHABLE', fault.unreachable) }}
      </span>
      <span
        v-if="fault.told"
        class="text-sm text-slate-500 dark:text-slate-400"
        data-test="answers"
      >
        ·
        {{
          t('ANSWERS', {
            told: fault.told,
            worked: fault.worked,
            still: fault.still,
          })
        }}
      </span>
    </div>

    <div
      v-if="fault.writable && (!isFixed || fault.pending)"
      class="grid gap-6 mt-3"
      :class="isFixed ? '' : 'lg:grid-cols-2'"
    >
      <div v-if="!isFixed" class="flex flex-col gap-2">
        <label class="!m-0">
          {{ t('WORKAROUND') }}
          <textarea
            v-model="workaround"
            rows="2"
            maxlength="500"
            class="!mb-0 mt-1"
            data-test="workaround"
            :placeholder="t('WORKAROUND_PLACEHOLDER')"
          />
        </label>
        <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
          {{ t('WORKAROUND_HINT') }}
        </p>
        <div class="flex justify-end mt-auto">
          <woot-button
            size="small"
            variant="smooth"
            data-test="confirm"
            :is-loading="busy === 'confirm'"
            :is-disabled="!canConfirm || !!busy"
            @click="confirm"
          >
            {{ fault.confirmed ? t('SAVE') : t('CONFIRM') }}
          </woot-button>
        </div>
      </div>

      <div class="flex flex-col gap-2">
        <label class="!m-0">
          {{ t('NOTICE') }}
          <textarea
            v-model="text"
            rows="2"
            maxlength="1000"
            class="!mb-0 mt-1"
            data-test="notice"
          />
        </label>
        <p class="m-0 text-xs text-slate-500 dark:text-slate-400">
          {{ t('NOTICE_HINT') }}
        </p>
        <div class="flex flex-wrap items-center justify-between gap-2 mt-auto">
          <label class="flex items-center gap-2 !m-0">
            <input
              v-model="published"
              type="checkbox"
              class="!m-0"
              data-test="published"
            />
            {{ t('PUBLISHED') }}
          </label>
          <woot-button
            size="small"
            icon="send"
            data-test="send"
            :is-loading="busy === 'notice'"
            :is-disabled="!canSend || !!busy"
            @click="sendNotice"
          >
            {{ tc('SEND', fault.pending) }}
          </woot-button>
        </div>
      </div>
    </div>
    <p
      v-else-if="fault.workaround"
      class="m-0 mt-2 text-sm text-slate-600 dark:text-slate-300"
    >
      {{ t('WORKAROUND') }}: {{ fault.workaround }}
    </p>
  </div>
</template>
