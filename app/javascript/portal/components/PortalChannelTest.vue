<script>
// Soporte eficiente · Test del canal (docs/soporte_eficiente_plan.md): la tarjeta de una respuesta de Dali. La persona la
// empieza con un botón; mientras corre se pregunta cada pocos segundos si ya llegó, y al terminar el servidor devuelve lo
// que dice Dali (evento «done»). Si recarga la página, sigue esperando donde iba.
import CommunityAPI from '../api/community';

const EVERY = 4000;

export default {
  props: {
    portalSlug: { type: String, required: true },
    messageId: { type: Number, required: true },
    test: { type: Object, required: true },
    buttonStyle: { type: Object, default: () => ({}) },
    t: { type: Function, required: true },
  },
  data() {
    return {
      busy: false,
      error: '',
      timer: null,
      now: Math.floor(Date.now() / 1000),
    };
  },
  computed: {
    running() {
      return this.test.status === 'running';
    },
    title() {
      return this.fill('channel_test_title', { inbox: this.test.inbox_name });
    },
    // Por correo escribe Dali primero; en los demás, la persona.
    daliWritesFirst() {
      return this.test.mode === 'send_first';
    },
    waitsReply() {
      return this.running && this.test.receive_status === 'pending';
    },
    timeLeft() {
      const left = Math.max(0, (this.test.deadline || 0) - this.now);
      const seconds = String(left % 60).padStart(2, '0');
      return `${Math.floor(left / 60)}:${seconds}`;
    },
    steps() {
      const send = ['send', this.test.send_status];
      const receive = ['receive', this.test.receive_status];
      return this.daliWritesFirst ? [send, receive] : [receive, send];
    },
  },
  mounted() {
    if (this.running) this.wait();
  },
  beforeDestroy() {
    this.stop();
  },
  methods: {
    fill(key, values) {
      return Object.keys(values).reduce(
        (text, name) => text.replace(`%{${name}}`, () => values[name]),
        this.t(key)
      );
    },
    icon(status) {
      if (['received', 'accepted', 'delivered'].includes(status)) return '✅';
      if (['failed', 'missed'].includes(status)) return '❌';
      if (status === 'unconfirmed') return '⚠️';
      return status === 'skipped' ? '➖' : '⏳';
    },
    wait() {
      this.stop();
      this.timer = setInterval(this.check, EVERY);
    },
    stop() {
      clearInterval(this.timer);
      this.timer = null;
    },
    async call(action) {
      if (this.busy) return;
      this.busy = true;
      this.error = '';
      try {
        const { data } = await CommunityAPI.channelTest(
          this.portalSlug,
          this.messageId,
          action
        );
        this.$emit('update', data.test);
        if (data.test.status === 'running') {
          if (!this.timer) this.wait();
        } else this.stop();
        if (data.message) this.$emit('done', data.message);
      } catch (e) {
        const response = (e && e.response) || {};
        // Sin red se sigue intentando; si ya no puede (sesión o permiso), se deja de preguntar.
        if (response.status) this.stop();
        if (response.status || action !== 'check')
          this.error =
            (response.data && response.data.error !== 'identify'
              ? response.data.error
              : '') || this.t('errors.generic');
      } finally {
        this.busy = false;
      }
    },
    // Al empezar la tarjeta crece: que se vea completa.
    async start() {
      await this.call('start');
      this.$nextTick(() => {
        if (this.$el.scrollIntoView)
          this.$el.scrollIntoView({ block: 'nearest' });
      });
    },
    check() {
      this.now = Math.floor(Date.now() / 1000);
      this.call('check');
    },
  },
};
</script>

<template>
  <div
    class="p-3 mt-3 border border-solid rounded-lg border-slate-200 dark:border-slate-700"
    data-test="portal-channel-test"
  >
    <p class="m-0 text-sm font-medium text-slate-800 dark:text-slate-100">
      {{ title }}
    </p>

    <div v-if="test.status === 'ready'" class="flex flex-wrap gap-2 mt-3">
      <button
        type="button"
        :disabled="busy"
        class="px-3 py-1.5 text-sm font-medium text-white rounded-lg bg-slate-900 disabled:opacity-50"
        :style="buttonStyle"
        data-test="portal-channel-test-start"
        @click="start"
      >
        {{ t('channel_test_start') }}
      </button>
    </div>

    <p
      v-else-if="test.status === 'cancelled'"
      class="mt-2 mb-0 text-sm text-slate-500 dark:text-slate-400"
    >
      {{ t('channel_test_cancelled') }}
    </p>

    <template v-else>
      <div
        v-if="waitsReply"
        class="mt-2 text-sm text-slate-700 dark:text-slate-200"
      >
        <p v-if="daliWritesFirst" class="m-0">
          {{ fill('channel_test_reply_email', { email: test.email }) }}
        </p>
        <template v-else>
          <p class="m-0">
            {{ fill('channel_test_write', { address: test.address }) }}
          </p>
          <p class="flex flex-wrap items-center gap-3 mt-2 mb-0">
            <code
              class="px-2 py-1 text-base font-semibold rounded select-all bg-slate-100 dark:bg-slate-800"
            >
              {{ test.code }}
            </code>
            <a
              v-if="test.link"
              :href="test.link"
              target="_blank"
              rel="noopener noreferrer"
              class="font-medium underline"
            >
              {{ t('channel_test_open') }}
            </a>
          </p>
        </template>
      </div>

      <ul class="p-0 mt-3 mb-0 text-sm list-none" aria-live="polite">
        <li
          v-for="[step, status] in steps"
          :key="step"
          class="text-slate-700 dark:text-slate-200"
        >
          <span aria-hidden="true">{{ icon(status) }}</span>
          {{ t(`channel_test_${step}`) }}:
          {{ t(`channel_test_status.${status}`) }}
        </li>
      </ul>

      <div v-if="running" class="flex flex-wrap items-center gap-3 mt-3">
        <span
          v-if="waitsReply"
          class="text-xs text-slate-500 dark:text-slate-400"
        >
          {{ fill('channel_test_wait', { time: timeLeft }) }}
        </span>
        <button
          type="button"
          class="text-sm underline text-slate-600 dark:text-slate-300"
          data-test="portal-channel-test-cancel"
          @click="call('cancel')"
        >
          {{ t('channel_test_cancel') }}
        </button>
      </div>
    </template>

    <p v-if="error" class="mt-2 mb-0 text-sm text-red-600 dark:text-red-400">
      {{ error }}
    </p>
  </div>
</template>
