<script>
// Cuentas alternas: la franja de arriba («Cuenta alterna de … · Entraste como … · Cambiar rol · Volver a …»).
import { mapGetters } from 'vuex';
import AlternateAccountsAPI from 'dashboard/api/alternateAccounts';
import { isAlternate, parentOf } from 'dashboard/helper/alternateAccounts';
import AlternateRolePicker from './AlternateRolePicker.vue';
import { roleLabel } from './roles';

export default {
  components: { AlternateRolePicker },
  data() {
    return { status: null, picking: false };
  },
  computed: {
    ...mapGetters({
      accountId: 'getCurrentAccountId',
      currentUser: 'getCurrentUser',
      account: 'accounts/getAccount',
    }),
    alternate() {
      return isAlternate(this.currentUser, this.accountId);
    },
    parentId() {
      return parentOf(this.currentUser, this.accountId);
    },
    parentName() {
      return (this.status && this.status.parent_name) || '';
    },
    accountName() {
      const account = this.account(this.accountId);
      return (account && account.name) || '';
    },
    roleName() {
      return roleLabel(this.$t.bind(this), this.status && this.status.role);
    },
    contactsFull() {
      return (
        !!this.status && this.status.contacts >= this.status.contact_limit
      );
    },
    aiFull() {
      return !!this.status && this.status.ai_used >= this.status.ai_limit;
    },
  },
  watch: {
    accountId: {
      immediate: true,
      handler() {
        this.load();
      },
    },
  },
  methods: {
    async load() {
      this.status = null;
      if (!this.alternate) return;
      try {
        const { data } = await AlternateAccountsAPI.entryStatus(this.accountId);
        this.status = data;
      } catch (e) {
        this.status = null;
      }
    },
    back() {
      window.location.href = `/app/accounts/${this.parentId}/dashboard`;
    },
  },
};
</script>

<template>
  <div
    v-if="alternate"
    class="flex flex-wrap items-center justify-center gap-x-3 gap-y-1 px-4 py-1.5 text-sm text-amber-900 bg-amber-100 border-b border-amber-200"
    data-test="alternate-banner"
  >
    <span class="font-medium">
      {{ $t('ALTERNATES.BANNER.TEXT', { parent: parentName }) }}
    </span>
    <span v-if="roleName">
      · {{ $t('ALTERNATES.BANNER.ROLE', { role: roleName }) }}
    </span>
    <button
      type="button"
      class="underline"
      data-test="alternate-change-role"
      @click="picking = true"
    >
      {{ $t('ALTERNATES.BANNER.CHANGE_ROLE') }}
    </button>
    <button
      type="button"
      class="underline"
      data-test="alternate-back"
      @click="back"
    >
      {{ $t('ALTERNATES.BANNER.BACK', { parent: parentName }) }}
    </button>
    <span v-if="contactsFull" class="font-medium text-red-700">
      {{
        $t('ALTERNATES.BANNER.CONTACTS_FULL', { limit: status.contact_limit })
      }}
    </span>
    <span v-if="aiFull" class="font-medium text-red-700">
      {{ $t('ALTERNATES.BANNER.AI_FULL') }}
    </span>
    <AlternateRolePicker
      v-if="picking"
      :show="picking"
      :account-id="accountId"
      :account-name="accountName"
      :current-role="status ? status.role : ''"
      @close="picking = false"
    />
  </div>
</template>
