<script>
// Selector de empresa. Cuentas alternas (2026-12-18): cada principal con sus alternas debajo; al entrar a una se
// escoge el rol (el Administrador de la principal entra como Administrador y cambia de rol desde la franja). El
// Administrador de la principal las crea («+ Cuenta alterna», en lugar de «Nueva cuenta») y las administra.
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import AlternateAccountsAPI from 'dashboard/api/alternateAccounts';
import {
  findAccount,
  groupAccounts,
  markEntered,
  parentOf,
} from 'dashboard/helper/alternateAccounts';
import AlternateRolePicker from 'dashboard/components/alternates/AlternateRolePicker.vue';
import AlternateAccountForm from 'dashboard/components/alternates/AlternateAccountForm.vue';

export default {
  components: { AlternateRolePicker, AlternateAccountForm },
  props: {
    showAccountModal: {
      type: Boolean,
      default: true,
    },
  },
  data() {
    return {
      alternates: [],
      users: [],
      canManage: false,
      confirmed: true,
      picking: null,
      editing: null,
      showForm: false,
    };
  },
  computed: {
    ...mapGetters({
      accountId: 'getCurrentAccountId',
      currentUser: 'getCurrentUser',
    }),
    principalId() {
      return parentOf(this.currentUser, this.accountId) || this.accountId;
    },
    rows() {
      const rows = groupAccounts(this.currentUser.accounts || []);
      const known = rows.map(row => row.id);
      const outside = this.alternates
        .filter(alternate => !known.includes(alternate.id))
        .map(alternate => ({
          ...alternate,
          alternate: true,
          parent_account_id: this.principalId,
          outside: true,
        }));
      if (!outside.length) return rows;
      const last = rows.reduce(
        (index, row, i) =>
          row.id === this.principalId ||
          row.parent_account_id === this.principalId
            ? i
            : index,
        rows.length - 1
      );
      return [...rows.slice(0, last + 1), ...outside, ...rows.slice(last + 1)];
    },
  },
  watch: {
    showAccountModal: {
      immediate: true,
      handler(value) {
        if (value) this.loadAlternates();
      },
    },
  },
  methods: {
    async loadAlternates() {
      const principal = findAccount(this.currentUser, this.principalId);
      if (!principal || principal.parent_account_id) return;
      try {
        const { data } = await AlternateAccountsAPI.listFor(this.principalId);
        this.alternates = data.alternate_accounts || [];
        this.users = data.users || [];
        this.canManage = !!data.can_manage;
        this.confirmed = data.confirmed !== false;
      } catch (e) {
        this.alternates = [];
        this.canManage = false;
      }
    },
    alternateInfo(id) {
      return this.alternates.find(alternate => alternate.id === id);
    },
    roleText(account) {
      return account.custom_role_id ? account.custom_role.name : account.role;
    },
    isPrincipalAdmin(account) {
      const parent = findAccount(this.currentUser, account.parent_account_id);
      return !!parent && parent.role === 'administrator';
    },
    async onChangeAccount(account) {
      if (account.outside) return;
      if (!account.alternate) {
        window.location.href = `/app/accounts/${account.id}/dashboard`;
        return;
      }
      if (this.isPrincipalAdmin(account)) {
        try {
          await AlternateAccountsAPI.enter(account.id, 'administrator');
          markEntered(account.id);
          window.location.href = `/app/accounts/${account.id}/dashboard`;
        } catch (e) {
          useAlert(this.$t('ALTERNATES.ROLE.ERROR'));
        }
        return;
      }
      this.picking = account;
    },
    openForm(alternate) {
      this.editing = alternate || null;
      this.showForm = true;
    },
    async onSaved() {
      this.showForm = false;
      this.editing = null;
      await this.$store.dispatch('setUser');
      await this.loadAlternates();
    },
  },
};
</script>

<template>
  <div>
    <!-- Los modales de alternas van aparte: dentro del selector no se ven. -->
    <woot-modal
      :show="showAccountModal && !picking && !showForm"
      :on-close="() => $emit('closeAccountModal')"
    >
      <woot-modal-header
        :header-title="$t('SIDEBAR_ITEMS.CHANGE_ACCOUNTS')"
        :header-content="$t('SIDEBAR_ITEMS.SELECTOR_SUBTITLE')"
      />
      <div class="px-8 py-4">
        <div
          v-for="account in rows"
          :id="`account-${account.id}`"
          :key="account.id"
          class="flex items-center gap-2 pt-0 pb-0"
          :class="{ 'pl-6': account.alternate }"
        >
          <button
            class="flex items-center justify-between w-full px-4 py-3 rounded-lg cursor-pointer expanded clear link hover:underline hover:bg-slate-25 dark:hover:bg-slate-900"
            :class="{ 'cursor-default opacity-60': account.outside }"
            :data-test="`account-row-${account.id}`"
            @click="onChangeAccount(account)"
          >
            <span class="w-full">
              <label :for="account.name" class="text-left rtl:text-right">
                <div
                  class="flex items-center gap-2 text-lg font-medium leading-5 text-slate-700 dark:text-slate-100 hover:underline-offset-4"
                >
                  {{ account.name }}
                  <span
                    v-if="account.alternate"
                    class="px-1.5 py-0.5 text-xs font-medium rounded bg-amber-100 text-amber-800"
                  >
                    {{ $t('ALTERNATES.BADGE') }}
                  </span>
                </div>
                <div
                  class="text-xs font-medium lowercase text-slate-500 dark:text-slate-500 hover:underline-offset-4"
                >
                  <template v-if="account.outside">
                    {{ $t('ALTERNATES.NO_ACCESS') }}
                  </template>
                  <template v-else-if="!account.alternate">
                    {{ roleText(account) }}
                  </template>
                  <template v-else-if="alternateInfo(account.id)">
                    {{
                      $t('ALTERNATES.FORM.CONTACTS', {
                        count: alternateInfo(account.id).contacts,
                        limit: alternateInfo(account.id).contact_limit,
                      })
                    }}
                  </template>
                </div>
              </label>
            </span>
            <fluent-icon
              v-show="account.id === accountId"
              class="text-slate-800 dark:text-slate-100"
              icon="checkmark-circle"
              type="solid"
              size="24"
            />
          </button>
          <woot-button
            v-if="canManage && account.alternate && alternateInfo(account.id)"
            size="small"
            variant="clear"
            color-scheme="secondary"
            :data-test="`alternate-manage-${account.id}`"
            @click="openForm(alternateInfo(account.id))"
          >
            {{ $t('ALTERNATES.MANAGE') }}
          </woot-button>
        </div>
      </div>

      <div v-if="canManage" class="flex flex-col gap-2 px-8 pt-2 pb-8">
        <p class="text-xs text-slate-500">
          {{ confirmed ? $t('ALTERNATES.HINT') : $t('ALTERNATES.UNCONFIRMED') }}
        </p>
        <button
          class="w-full button success large expanded nice"
          :disabled="!confirmed"
          data-test="alternate-add"
          @click="openForm(null)"
        >
          {{ $t('ALTERNATES.ADD') }}
        </button>
      </div>
    </woot-modal>
    <AlternateRolePicker
      v-if="picking"
      :show="!!picking"
      :account-id="picking.id"
      :account-name="picking.name"
      @close="picking = null"
    />
    <AlternateAccountForm
      v-if="showForm"
      :show="showForm"
      :principal-id="principalId"
      :alternate="editing"
      :users="users"
      :current-user-id="currentUser.id"
      @close="showForm = false"
      @saved="onSaved"
    />
  </div>
</template>
