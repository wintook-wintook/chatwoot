<!--
  CrmZeus S1 corregido — Sincronización › Vendedores: qué usuario de la cuenta es cada
  vendedor del ERP (account_users.erp_seller_id). La lista se lee en vivo del ERP; no se
  crean usuarios. «Proponer por nombre» solo llena los selectores: se guarda con
  «Guardar ligas», todas a la vez. Solo el Administrador.
-->
<script>
import { useAlert } from 'dashboard/composables';
import CrmCatalogs from 'dashboard/api/crmCatalogs';
import { errorMessage, proposeSellerLinks } from './crmHelpers';

export default {
  name: 'CrmSellerLinks',
  data() {
    return {
      loading: false,
      saving: false,
      error: '',
      sellers: [],
      users: [],
      links: {}, // { erp_id: user_id | null }
      saved: {},
    };
  },
  computed: {
    busy() {
      return this.loading || this.saving;
    },
    dirty() {
      return this.sellers.some(
        ({ erp_id: id }) => this.links[id] !== this.saved[id]
      );
    },
  },
  mounted() {
    this.load();
  },
  methods: {
    apply({ company, sellers, users }) {
      const links = {};
      sellers.forEach(({ erp_id: id }) => {
        const user = users.find(item => item.erp_seller_id === id);
        links[id] = user ? user.id : null;
      });
      this.sellers = sellers;
      this.users = users;
      this.links = links;
      this.saved = { ...links };
      this.$emit('company', company);
      this.$emit('mismatch', '');
    },
    // Otra empresa: el aviso con «Desligar todo» lo enseña SyncPanel.
    fail(error) {
      const body = error?.response?.data || {};
      if (body.company_mismatch) this.$emit('mismatch', body.message);
      else this.error = errorMessage(error, this.$t('CRM_ZEUS.ERROR'));
    },
    async load() {
      this.loading = true;
      this.error = '';
      try {
        const { data } = await CrmCatalogs.sellerLinks();
        this.apply(data);
      } catch (error) {
        this.sellers = [];
        this.fail(error);
      } finally {
        this.loading = false;
      }
    },
    async save() {
      this.saving = true;
      this.error = '';
      try {
        const { data } = await CrmCatalogs.saveSellerLinks(
          this.sellers.map(({ erp_id: id }) => ({
            erp_id: id,
            user_id: this.links[id],
          }))
        );
        this.apply(data);
        useAlert(this.$t('CRM_ZEUS.SYNC.SELLERS.SAVED'));
      } catch (error) {
        this.fail(error);
      } finally {
        this.saving = false;
      }
    },
    propose() {
      const proposed = proposeSellerLinks(this.sellers, this.users, this.links);
      const count = this.sellers.filter(
        ({ erp_id: id }) => proposed[id] !== this.links[id]
      ).length;
      this.links = proposed;
      useAlert(
        count
          ? this.$t('CRM_ZEUS.SYNC.SELLERS.PROPOSED', { count })
          : this.$t('CRM_ZEUS.SYNC.SELLERS.NOTHING_PROPOSED')
      );
    },
    isTaken(user, erpId) {
      return this.sellers.some(
        ({ erp_id: id }) => id !== erpId && this.links[id] === user.id
      );
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
      {{ $t('CRM_ZEUS.SYNC.SELLERS.DESCRIPTION') }}
    </p>
    <div class="flex items-center gap-2">
      <woot-button
        size="small"
        :is-loading="saving"
        :disabled="busy || !dirty"
        @click="save"
      >
        {{ $t('CRM_ZEUS.SYNC.SELLERS.SAVE') }}
      </woot-button>
      <woot-button
        size="small"
        variant="smooth"
        :disabled="busy || !sellers.length"
        @click="propose"
      >
        {{ $t('CRM_ZEUS.SYNC.SELLERS.PROPOSE') }}
      </woot-button>
      <woot-button
        size="small"
        variant="clear"
        icon="arrow-clockwise"
        :disabled="busy"
        @click="load"
      >
        {{ $t('CRM_ZEUS.SYNC.SELLERS.RELOAD') }}
      </woot-button>
      <span v-if="dirty" class="ml-auto text-sm italic text-slate-500">
        {{ $t('CRM_ZEUS.SYNC.SELLERS.UNSAVED') }}
      </span>
    </div>
    <p v-if="error" class="m-0 text-sm text-red-600">{{ error }}</p>
    <p v-if="loading" class="m-0 text-sm italic text-slate-500">
      {{ $t('CRM_ZEUS.SYNC.SELLERS.LOADING') }}
    </p>
    <div
      v-else-if="sellers.length"
      class="overflow-auto border rounded-md max-h-[28rem] border-slate-100 dark:border-slate-700"
    >
      <table class="w-full text-sm">
        <thead>
          <tr class="text-left text-slate-500">
            <th class="px-3 py-2 font-medium">
              {{ $t('CRM_ZEUS.SYNC.SELLERS.ERP_SELLER') }}
            </th>
            <th class="px-3 py-2 font-medium">
              {{ $t('CRM_ZEUS.SYNC.SELLERS.USER') }}
            </th>
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="seller in sellers"
            :key="seller.erp_id"
            class="border-t border-slate-100 dark:border-slate-700"
          >
            <td class="px-3 py-2 text-slate-800 dark:text-slate-100">
              {{ seller.name }}
              <span class="text-xs text-slate-500">{{ seller.code }}</span>
            </td>
            <td class="px-3 py-2">
              <select
                v-model="links[seller.erp_id]"
                class="!mb-0"
                :disabled="busy"
              >
                <option :value="null">
                  {{ $t('CRM_ZEUS.SYNC.SELLERS.NO_USER') }}
                </option>
                <option
                  v-for="user in users"
                  :key="user.id"
                  :value="user.id"
                  :disabled="isTaken(user, seller.erp_id)"
                >
                  {{ `${user.name} (${user.email})` }}
                </option>
              </select>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    <p v-else-if="!error" class="m-0 text-sm text-slate-500">
      {{ $t('CRM_ZEUS.SYNC.SELLERS.EMPTY') }}
    </p>
  </div>
</template>
