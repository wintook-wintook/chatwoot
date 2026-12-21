<script>
// Centro de ayuda · Comunidad (D1): quién eres antes de comentar (F1) o usar el chat (F5).
// Portal de Dali: iniciar sesión en el panel. Portales de clientes: nombre y correo + código por correo.
import CommunityAPI from '../api/community';

export default {
  props: {
    portalSlug: { type: String, required: true },
    t: { type: Function, required: true },
    needs: { type: String, required: true }, // 'login' | 'email'
    loginUrl: { type: String, default: '/app/login' },
    accentColor: { type: String, default: '' },
    loginText: { type: String, default: '' },
    identifyText: { type: String, default: '' },
  },
  data() {
    return {
      step: 'email',
      name: '',
      email: '',
      code: '',
      sending: false,
      error: '',
    };
  },
  computed: {
    buttonStyle() {
      return this.accentColor ? { backgroundColor: this.accentColor } : {};
    },
    codeSentText() {
      return this.t('code_sent').replace('{email}', this.email);
    },
  },
  methods: {
    errorFor(e) {
      const data = (e && e.response && e.response.data) || {};
      const key = data.result || data.error;
      if (e && e.response && e.response.status === 429)
        return this.t('errors.too_many');
      if (['wrong', 'expired', 'invalid_email', 'name'].includes(key))
        return this.t(`errors.${key}`);
      return this.t('errors.generic');
    },
    async requestCode() {
      this.error = '';
      this.sending = true;
      try {
        await CommunityAPI.requestCode(this.portalSlug, {
          name: this.name,
          email: this.email,
        });
        this.step = 'code';
      } catch (e) {
        this.error = this.errorFor(e);
      } finally {
        this.sending = false;
      }
    },
    async verifyCode() {
      this.error = '';
      this.sending = true;
      try {
        const { data } = await CommunityAPI.verifyCode(this.portalSlug, {
          name: this.name,
          email: this.email,
          code: this.code,
        });
        this.code = '';
        this.$emit('identified', data.viewer);
      } catch (e) {
        this.error = this.errorFor(e);
      } finally {
        this.sending = false;
      }
    },
  },
};
</script>

<template>
  <div>
    <div
      v-if="needs === 'login'"
      class="flex flex-wrap items-center gap-3 rounded-lg bg-slate-50 dark:bg-slate-800 p-4 text-sm text-slate-700 dark:text-slate-200"
      data-test="community-login"
    >
      <span>{{ loginText || t('login_needed') }}</span>
      <a
        :href="loginUrl"
        class="rounded-md px-3 py-1.5 text-white font-medium"
        :style="buttonStyle"
        :class="{ 'bg-slate-800': !accentColor }"
        data-turbolinks="false"
      >
        {{ t('login') }}
      </a>
    </div>

    <form
      v-else-if="step === 'email'"
      class="rounded-lg bg-slate-50 dark:bg-slate-800 p-4 space-y-3"
      data-test="community-identify"
      @submit.prevent="requestCode"
    >
      <p class="text-sm text-slate-700 dark:text-slate-200">
        {{ identifyText || t('identify_title') }}
      </p>
      <div class="flex flex-col gap-2 md:flex-row">
        <input
          v-model="name"
          type="text"
          maxlength="80"
          required
          :placeholder="t('name')"
          class="flex-1 rounded-md border border-solid border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-2 text-sm"
          data-test="community-name"
        />
        <input
          v-model="email"
          type="email"
          maxlength="120"
          required
          :placeholder="t('email')"
          class="flex-1 rounded-md border border-solid border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-2 text-sm"
          data-test="community-email"
        />
        <button
          type="submit"
          :disabled="sending"
          class="rounded-md px-3 py-2 text-sm text-white font-medium disabled:opacity-50"
          :style="buttonStyle"
          :class="{ 'bg-slate-800': !accentColor }"
          data-test="community-send-code"
        >
          {{ t('send_code') }}
        </button>
      </div>
    </form>

    <form
      v-else
      class="rounded-lg bg-slate-50 dark:bg-slate-800 p-4 space-y-3"
      data-test="community-code-form"
      @submit.prevent="verifyCode"
    >
      <p class="text-sm text-slate-700 dark:text-slate-200">
        {{ codeSentText }}
      </p>
      <div class="flex flex-wrap gap-2">
        <input
          v-model="code"
          type="text"
          inputmode="numeric"
          maxlength="6"
          required
          :placeholder="t('code')"
          class="w-40 rounded-md border border-solid border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-2 text-sm tracking-widest"
          data-test="community-code"
        />
        <button
          type="submit"
          :disabled="sending"
          class="rounded-md px-3 py-2 text-sm text-white font-medium disabled:opacity-50"
          :style="buttonStyle"
          :class="{ 'bg-slate-800': !accentColor }"
          data-test="community-verify"
        >
          {{ t('verify') }}
        </button>
        <button
          type="button"
          class="text-sm text-slate-500"
          @click="step = 'email'"
        >
          {{ t('cancel') }}
        </button>
      </div>
    </form>
    <p
      v-if="error"
      class="mt-2 text-sm text-red-600 dark:text-red-400"
      data-test="community-identify-error"
    >
      {{ error }}
    </p>
  </div>
</template>
