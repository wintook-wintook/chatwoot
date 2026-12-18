<script>
// Cuentas alternas: crear o editar una (nombre y quién entra) y borrarla. Solo el Administrador de la principal.
import { useAlert } from 'dashboard/composables';
import AlternateAccountsAPI from 'dashboard/api/alternateAccounts';
import { roleLabel } from './roles';

export default {
  props: {
    show: { type: Boolean, default: false },
    principalId: { type: Number, required: true },
    alternate: { type: Object, default: null },
    users: { type: Array, default: () => [] },
    currentUserId: { type: Number, default: null },
  },
  emits: ['close', 'saved'],
  data() {
    return {
      name: '',
      userIds: [],
      saving: false,
      confirmName: '',
      deleting: false,
    };
  },
  computed: {
    editing() {
      return !!this.alternate;
    },
    title() {
      return this.editing
        ? this.$t('ALTERNATES.FORM.EDIT_TITLE', { name: this.alternate.name })
        : this.$t('ALTERNATES.FORM.CREATE_TITLE');
    },
    canDelete() {
      return (
        this.editing &&
        this.confirmName.trim().toLowerCase() ===
          this.alternate.name.trim().toLowerCase()
      );
    },
  },
  watch: {
    show: {
      immediate: true,
      handler(value) {
        if (!value) return;
        this.name = this.editing ? this.alternate.name : '';
        const ids = this.editing ? this.alternate.user_ids : [];
        this.userIds = [...new Set([...ids, this.currentUserId])].filter(
          Boolean
        );
        this.confirmName = '';
      },
    },
  },
  methods: {
    roleName(key) {
      return roleLabel(this.$t.bind(this), key);
    },
    errorOf(e, fallback) {
      const message = e.response && e.response.data && e.response.data.error;
      return message || fallback;
    },
    async save() {
      this.saving = true;
      const data = { name: this.name, user_ids: this.userIds };
      try {
        if (this.editing) {
          await AlternateAccountsAPI.updateFor(
            this.principalId,
            this.alternate.id,
            data
          );
          useAlert(this.$t('ALTERNATES.FORM.SAVED'));
        } else {
          await AlternateAccountsAPI.createFor(this.principalId, data);
          useAlert(this.$t('ALTERNATES.FORM.CREATED'));
        }
        this.$emit('saved');
      } catch (e) {
        useAlert(this.errorOf(e, this.$t('ALTERNATES.FORM.ERROR')));
      } finally {
        this.saving = false;
      }
    },
    async remove() {
      this.deleting = true;
      try {
        await AlternateAccountsAPI.deleteFor(
          this.principalId,
          this.alternate.id,
          this.confirmName
        );
        useAlert(this.$t('ALTERNATES.DELETE.DONE'));
        this.$emit('saved');
      } catch (e) {
        useAlert(this.errorOf(e, this.$t('ALTERNATES.DELETE.ERROR')));
      } finally {
        this.deleting = false;
      }
    },
  },
};
</script>

<template>
  <woot-modal :show="show" :on-close="() => $emit('close')">
    <woot-modal-header
      :header-title="title"
      :header-content="$t('ALTERNATES.FORM.DESCRIPTION')"
    />
    <form class="flex flex-col gap-4 px-8 pb-8" @submit.prevent="save">
      <label>
        {{ $t('ALTERNATES.FORM.NAME') }}
        <input
          v-model="name"
          type="text"
          maxlength="80"
          data-test="alternate-name"
          :placeholder="$t('ALTERNATES.FORM.NAME_PLACEHOLDER')"
        />
      </label>
      <div>
        <p class="mb-1 text-sm font-medium text-slate-700 dark:text-slate-200">
          {{ $t('ALTERNATES.FORM.USERS') }}
        </p>
        <p class="mb-2 text-xs text-slate-500">
          {{ $t('ALTERNATES.FORM.USERS_HINT') }}
        </p>
        <div class="flex flex-col gap-1 overflow-auto max-h-60">
          <label
            v-for="user in users"
            :key="user.id"
            class="flex items-center gap-2 text-sm"
          >
            <input
              v-model="userIds"
              type="checkbox"
              :value="user.id"
              :disabled="user.id === currentUserId"
              :data-test="`alternate-user-${user.id}`"
            />
            <span>{{ user.name }}</span>
            <span class="text-xs text-slate-500">
              {{ roleName(user.role) }}
              <template v-if="user.id === currentUserId">
                · {{ $t('ALTERNATES.FORM.YOU') }}
              </template>
            </span>
          </label>
        </div>
      </div>
      <div class="flex justify-end gap-2">
        <woot-button
          type="button"
          variant="clear"
          @click.prevent="$emit('close')"
        >
          {{ $t('ALTERNATES.FORM.CANCEL') }}
        </woot-button>
        <woot-button
          :is-disabled="!name.trim() || saving"
          :is-loading="saving"
          data-test="alternate-save"
        >
          {{
            editing
              ? $t('ALTERNATES.FORM.SAVE')
              : $t('ALTERNATES.FORM.CREATE')
          }}
        </woot-button>
      </div>
      <div
        v-if="editing"
        class="pt-4 mt-2 border-t border-slate-100 dark:border-slate-700"
      >
        <p class="mb-1 text-sm font-medium text-red-700">
          {{ $t('ALTERNATES.DELETE.TITLE', { name: alternate.name }) }}
        </p>
        <p class="mb-2 text-xs text-slate-500">
          {{ $t('ALTERNATES.DELETE.MESSAGE') }}
        </p>
        <div class="flex items-center gap-2">
          <input
            v-model="confirmName"
            type="text"
            class="!mb-0"
            data-test="alternate-confirm-name"
            :placeholder="alternate.name"
          />
          <woot-button
            type="button"
            color-scheme="alert"
            :is-disabled="!canDelete || deleting"
            :is-loading="deleting"
            data-test="alternate-delete"
            @click.prevent="remove"
          >
            {{ $t('ALTERNATES.DELETE.CONFIRM') }}
          </woot-button>
        </div>
      </div>
    </form>
  </woot-modal>
</template>
