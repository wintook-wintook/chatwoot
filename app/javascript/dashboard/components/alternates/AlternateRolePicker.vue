<script>
// Cuentas alternas: «¿Con qué rol quieres entrar?». Al escoger, entra con ese rol (o lo cambia) y abre la alterna.
import { useAlert } from 'dashboard/composables';
import AlternateAccountsAPI from 'dashboard/api/alternateAccounts';
import { markEntered } from 'dashboard/helper/alternateAccounts';
import { roleLabel, roleHint } from './roles';

export default {
  props: {
    show: { type: Boolean, default: false },
    accountId: { type: Number, required: true },
    accountName: { type: String, default: '' },
    currentRole: { type: String, default: '' },
  },
  emits: ['close'],
  data() {
    return { roles: [], loading: false, saving: '' };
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
    label(key) {
      return roleLabel(this.$t.bind(this), key);
    },
    hint(key) {
      return roleHint(this.$t.bind(this), key);
    },
    async load() {
      this.loading = true;
      try {
        const { data } = await AlternateAccountsAPI.entryStatus(this.accountId);
        this.roles = data.roles || [];
      } catch (e) {
        this.roles = [];
      } finally {
        this.loading = false;
      }
    },
    async pick(role) {
      this.saving = role;
      try {
        await AlternateAccountsAPI.enter(this.accountId, role);
        markEntered(this.accountId);
        window.location.href = `/app/accounts/${this.accountId}/dashboard`;
      } catch (e) {
        const message = e.response && e.response.data && e.response.data.error;
        useAlert(message || this.$t('ALTERNATES.ROLE.ERROR'));
        this.saving = '';
      }
    },
  },
};
</script>

<template>
  <woot-modal :show="show" :on-close="() => $emit('close')">
    <woot-modal-header
      :header-title="$t('ALTERNATES.ROLE.TITLE')"
      :header-content="$t('ALTERNATES.ROLE.DESCRIPTION', { name: accountName })"
    />
    <div class="px-8 pb-8">
      <woot-loading-state v-if="loading" message="" />
      <div v-else class="flex flex-col gap-2" data-test="alternate-roles">
        <button
          v-for="role in roles"
          :key="role"
          type="button"
          class="flex flex-col items-start w-full px-4 py-3 text-left border rounded-lg border-slate-100 dark:border-slate-700 hover:bg-slate-25 dark:hover:bg-slate-800"
          :class="{ 'border-woot-500': role === currentRole }"
          :disabled="!!saving"
          :data-test="`alternate-role-${role}`"
          @click="pick(role)"
        >
          <span class="text-sm font-medium text-slate-800 dark:text-slate-100">
            {{ label(role) }}
          </span>
          <span class="text-xs text-slate-500 dark:text-slate-400">
            {{ hint(role) }}
          </span>
        </button>
      </div>
    </div>
  </woot-modal>
</template>
