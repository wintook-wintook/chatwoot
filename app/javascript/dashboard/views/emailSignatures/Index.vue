<!--
  Catálogos › Firmas de correo: las firmas de la empresa, con imagen y texto, para escogerlas en las campañas por correo.
  La lista con cómo se ve cada una; crear y editar en SignatureEditor. Si una campaña la usa, para borrarla se escoge cuál
  queda en su lugar.
-->
<script>
import { useAlert } from 'dashboard/composables';
import EmailSignaturesAPI from 'dashboard/api/emailSignatures';
import { mapGetters } from 'vuex';
import { getUserAccess, canWriteArea } from 'dashboard/helper/accessHelper';
import SignatureEditor from './SignatureEditor.vue';

export default {
  name: 'EmailSignatures',
  components: { SignatureEditor },
  data() {
    return {
      list: [],
      logoUrl: '',
      company: '',
      loading: true,
      editing: null, // la que se edita; {} = nueva
      deleting: null, // { signature, campaigns, replacement }
      busy: false,
    };
  },
  computed: {
    ...mapGetters({
      currentUser: 'getCurrentUser',
      accountId: 'getCurrentAccountId',
    }),
    canEdit() {
      return canWriteArea(
        getUserAccess(this.currentUser, this.accountId),
        'campaigns'
      );
    },
    others() {
      return this.list.filter(s => s.id !== this.deleting?.signature.id);
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`EMAIL_SIGNATURES.${key}`, params);
    },
    async load() {
      try {
        const { data } = await EmailSignaturesAPI.list();
        this.list = data.payload;
        this.logoUrl = data.logo_url || '';
        this.company = data.company || '';
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      } finally {
        this.loading = false;
      }
    },
    saved() {
      this.editing = null;
      useAlert(this.t('SAVED'));
      this.load();
    },
    async duplicate(signature) {
      await this.run(() => EmailSignaturesAPI.duplicate(signature.id));
    },
    async makePrincipal(signature) {
      await this.run(() =>
        EmailSignaturesAPI.save(signature.id, { principal: true })
      );
    },
    askDelete(signature) {
      this.deleting = {
        signature,
        campaigns: signature.campaigns,
        replacement: 'none',
      };
    },
    async remove() {
      const { signature, campaigns, replacement } = this.deleting;
      const ok = await this.run(() =>
        EmailSignaturesAPI.remove(
          signature.id,
          campaigns.length ? replacement : undefined
        )
      );
      if (ok) this.deleting = null;
    },
    async run(action) {
      this.busy = true;
      try {
        await action();
        await this.load();
        return true;
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('ERROR'));
        return false;
      } finally {
        this.busy = false;
      }
    },
  },
};
</script>

<template>
  <div class="flex flex-col w-full h-full p-4 overflow-y-auto md:p-6">
    <SignatureEditor
      v-if="editing"
      :signature="editing"
      :logo-url="logoUrl"
      :company="company"
      @close="editing = null"
      @saved="saved"
    />
    <template v-else>
      <header class="flex flex-wrap items-start justify-between gap-3 mb-5">
        <div class="max-w-2xl">
          <h1
            class="m-0 text-xl font-semibold text-slate-900 dark:text-slate-25"
          >
            {{ t('TITLE') }}
          </h1>
          <p class="m-0 mt-1 text-sm text-slate-600 dark:text-slate-300">
            {{ t('ABOUT') }}
          </p>
        </div>
        <woot-button
          v-if="canEdit && list.length"
          icon="add"
          data-test="new-signature"
          @click="editing = {}"
        >
          {{ t('NEW') }}
        </woot-button>
      </header>
      <woot-loading-state v-if="loading" :message="t('LOADING')" />
      <div
        v-else-if="!list.length"
        class="flex flex-col items-start max-w-xl gap-3 p-5 border border-dashed rounded-lg border-slate-200 dark:border-slate-700"
      >
        <p class="m-0 text-sm">{{ t('EMPTY') }}</p>
        <woot-button
          v-if="canEdit"
          icon="add"
          data-test="new-signature"
          @click="editing = {}"
        >
          {{ t('NEW') }}
        </woot-button>
      </div>
      <ul v-else class="grid gap-4 m-0 list-none lg:grid-cols-2">
        <li
          v-for="signature in list"
          :key="signature.id"
          class="flex flex-col gap-3 p-4 border rounded-lg border-slate-100 dark:border-slate-700"
          data-test="signature-card"
        >
          <div class="flex flex-wrap items-center gap-2">
            <span class="text-sm font-semibold">{{ signature.name }}</span>
            <span
              v-if="signature.principal"
              class="px-2 py-0.5 text-xs rounded-full bg-woot-50 text-woot-700 dark:bg-woot-800 dark:text-woot-100"
            >
              {{ t('PRINCIPAL') }}
            </span>
            <span class="text-xs text-slate-500">
              {{
                signature.campaigns.length
                  ? t('USED_IN', { names: signature.campaigns.join(', ') })
                  : t('UNUSED')
              }}
            </span>
          </div>
          <div
            v-dompurify-html="signature.html || t('BLANK')"
            class="flex-1 px-4 py-1 overflow-x-auto bg-white border rounded-md border-slate-100"
          />
          <div v-if="canEdit" class="flex flex-wrap gap-x-4 gap-y-1 text-xs">
            <button
              type="button"
              class="text-woot-600 hover:underline"
              @click="editing = signature"
            >
              {{ t('EDIT') }}
            </button>
            <button
              type="button"
              class="text-woot-600 hover:underline"
              :disabled="busy"
              @click="duplicate(signature)"
            >
              {{ t('DUPLICATE') }}
            </button>
            <button
              v-if="!signature.principal"
              type="button"
              class="text-woot-600 hover:underline"
              :disabled="busy"
              @click="makePrincipal(signature)"
            >
              {{ t('MAKE_PRINCIPAL') }}
            </button>
            <button
              type="button"
              class="text-red-600 hover:underline"
              @click="askDelete(signature)"
            >
              {{ t('DELETE') }}
            </button>
          </div>
        </li>
      </ul>
    </template>

    <woot-modal :show="!!deleting" :on-close="() => (deleting = null)">
      <div v-if="deleting" class="flex flex-col gap-4 p-6">
        <h2 class="m-0 text-lg font-semibold">
          {{ t('DELETE_TITLE', { name: deleting.signature.name }) }}
        </h2>
        <template v-if="deleting.campaigns.length">
          <p class="m-0 text-sm">
            {{ t('DELETE_USED', { names: deleting.campaigns.join(', ') }) }}
          </p>
          <select v-model="deleting.replacement" class="!mb-0">
            <option value="none">{{ t('NO_SIGNATURE') }}</option>
            <option v-for="s in others" :key="s.id" :value="s.id">
              {{ s.name }}
            </option>
          </select>
        </template>
        <div class="flex justify-end gap-2">
          <woot-button
            variant="clear"
            color-scheme="secondary"
            @click="deleting = null"
          >
            {{ t('CANCEL') }}
          </woot-button>
          <woot-button
            color-scheme="alert"
            :is-loading="busy"
            data-test="confirm-delete"
            @click="remove"
          >
            {{ t('DELETE') }}
          </woot-button>
        </div>
      </div>
    </woot-modal>
  </div>
</template>
