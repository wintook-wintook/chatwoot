<!--
  Servicio › Obligaciones (Plan-Organizador-Sectores F2):
    · Obligaciones: tablero cliente × obligación del mes (pendiente, hecha, no aplica, vencida); un clic la marca hecha,
      el menú de la celda la deja «no aplica» o pendiente. Filtro por responsable. «Asignar a clientes» en bloque.
    · Documentos del mes (con la capacidad «Documentos del cliente»): qué mandó cada cliente y qué falta.
    · Vencimientos (va con Obligaciones): e.firma, CSD y lo que se le vence a cada cliente (ClientDeadlinesPanel).
    · Pagos del cliente (va siempre con Obligaciones): lo que el cliente paga a terceros y su comprobante
      (ClientPaymentsList; se registran en la ficha de la organización).
  Quien solo ve lo suyo, solo ve sus clientes (lo decide el servidor).
-->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import ObligationsAPI from 'dashboard/api/obligations';
import OrganizationsAPI from 'dashboard/api/organizations';
import { STATE_CLASSES, currentPeriod } from './obligationHelpers';
import ClientPaymentsList from '../clientPayments/ClientPaymentsList.vue';
import ClientDeadlinesPanel from '../clientDeadlines/ClientDeadlinesPanel.vue';

// ?tab= en la liga: documentos | pagos | vencimientos
const QUERY_TABS = {
  documentos: 'documents',
  pagos: 'payments',
  vencimientos: 'deadlines',
};
// Las que se cargan solas (no usan el mes ni el responsable de arriba).
const OWN_TABS = ['payments', 'deadlines'];

const T = 'OBLIGATIONS';
const NEXT = { pending: 'done', overdue: 'done', done: 'pending' };

export default {
  name: 'ObligationsBoard',
  components: { ClientPaymentsList, ClientDeadlinesPanel },
  data() {
    return {
      tab: QUERY_TABS[this.$route?.query?.tab] || 'board',
      period: currentPeriod(),
      userId: '',
      board: { types: [], clients: [], counts: {} },
      docs: [],
      loading: true,
      menu: null, // celda con su menú abierto
      assign: null, // { typeIds, orgIds, userId, q, results }
      busy: false,
    };
  },
  computed: {
    ...mapGetters({
      agents: 'agents/getAgents',
      accountId: 'getCurrentAccountId',
      hasCapability: 'accounts/hasCapability',
    }),
    hasDocuments() {
      return this.hasCapability(this.accountId, 'client_documents');
    },
    tabs() {
      const list = [{ key: 'board', label: this.t('TABS.BOARD') }];
      if (this.hasDocuments)
        list.push({ key: 'documents', label: this.t('TABS.DOCUMENTS') });
      list.push({ key: 'payments', label: this.t('TABS.PAYMENTS') });
      list.push({ key: 'deadlines', label: this.t('TABS.DEADLINES') });
      return list;
    },
    ownTab() {
      return OWN_TABS.includes(this.tab);
    },
    countItems() {
      return ['overdue', 'pending', 'done', 'not_applicable']
        .map(state => ({ state, count: this.board.counts[state] || 0 }))
        .filter(item => item.count);
    },
  },
  watch: {
    period: 'load',
    userId: 'load',
    tab: 'load',
  },
  mounted() {
    this.$store.dispatch('agents/get').catch(() => {});
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    stateClass(state) {
      return STATE_CLASSES[state] || STATE_CLASSES.pending;
    },
    shortDate(iso) {
      if (!iso) return '';
      const [, month, day] = iso.slice(0, 10).split('-');
      return `${day}/${month}`;
    },
    async load() {
      if (OWN_TABS.includes(this.tab)) {
        this.loading = false;
        return;
      }
      this.loading = true;
      try {
        if (this.tab === 'documents') {
          const { data } = await ObligationsAPI.documentStatus(this.period);
          this.docs = data.clients;
        } else {
          const { data } = await ObligationsAPI.board({
            period: this.period,
            user_id: this.userId || undefined,
          });
          this.board = data;
        }
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      } finally {
        this.loading = false;
      }
    },
    async mark(cell, status) {
      this.menu = null;
      try {
        const { data } = await ObligationsAPI.mark(cell.id, { status });
        Object.assign(cell, data.cell);
        await this.load();
      } catch (e) {
        useAlert(this.t('SAVE_ERROR'));
      }
    },
    toggle(cell) {
      this.mark(cell, NEXT[cell.state] || 'pending');
    },
    openMenu(key) {
      this.menu = this.menu === key ? null : key;
    },
    async openAssign() {
      let types = this.board.types;
      try {
        const { data } = await ObligationsAPI.types();
        types = data.types.filter(type => type.active);
      } catch (e) {
        // con los del tablero
      }
      this.assign = {
        types,
        typeIds: [],
        orgIds: [],
        userId: '',
        q: '',
        results: [],
      };
      this.searchOrgs();
    },
    async searchOrgs() {
      try {
        const { data } = await OrganizationsAPI.list({ q: this.assign.q });
        this.assign.results = data.organizations;
      } catch (e) {
        this.assign.results = [];
      }
    },
    async saveAssign() {
      this.busy = true;
      try {
        await ObligationsAPI.assign({
          obligation_type_ids: this.assign.typeIds,
          organization_ids: this.assign.orgIds,
          user_id: this.assign.userId || undefined,
        });
        this.assign = null;
        useAlert(this.t('ASSIGN.SAVED'));
        await this.load();
      } catch (e) {
        useAlert(this.t('SAVE_ERROR'));
      } finally {
        this.busy = false;
      }
    },
    async askNow() {
      this.busy = true;
      try {
        const { data } = await ObligationsAPI.askDocuments();
        useAlert(this.t('DOCS.ASKED', { count: data.cases }));
        await this.load();
      } catch (e) {
        useAlert(this.t('SAVE_ERROR'));
      } finally {
        this.busy = false;
      }
    },
    openClient(client) {
      if (client.organization_id) {
        this.$router.push({
          name: 'organization_detail',
          params: { organizationId: client.organization_id },
        });
      }
    },
  },
};
</script>

<template>
  <div class="flex flex-col w-full h-full min-h-0 p-4 overflow-y-auto">
    <div class="flex flex-wrap items-start gap-2 mb-3">
      <woot-sidemenu-icon />
      <div class="flex-1">
        <h1 class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100">
          {{ t('TITLE') }}
        </h1>
        <p class="m-0 mt-1 text-sm text-slate-600 dark:text-slate-400">
          {{
            tab === 'documents'
              ? t('DOCS.SUBTITLE')
              : tab === 'payments'
              ? t('PAYMENTS_SUBTITLE')
              : tab === 'deadlines'
              ? t('DEADLINES.SUBTITLE')
              : t('SUBTITLE')
          }}
        </p>
      </div>
      <input
        v-if="!ownTab"
        v-model="period"
        type="month"
        class="!mb-0 !w-44"
        data-test="obligations-month"
      />
      <select
        v-if="tab === 'board'"
        v-model="userId"
        class="!mb-0 !w-48"
        data-test="obligations-user"
      >
        <option value="">{{ t('ALL_USERS') }}</option>
        <option v-for="agent in agents" :key="agent.id" :value="agent.id">
          {{ agent.name }}
        </option>
      </select>
      <woot-button
        v-if="tab === 'board'"
        size="small"
        icon="add"
        @click="openAssign"
      >
        {{ t('ASSIGN.BUTTON') }}
      </woot-button>
      <woot-button
        v-else-if="tab === 'documents'"
        size="small"
        variant="smooth"
        :disabled="busy"
        @click="askNow"
      >
        {{ t('DOCS.ASK_NOW') }}
      </woot-button>
    </div>

    <nav
      v-if="tabs.length > 1"
      class="flex gap-1 mb-3 border-b border-slate-100 dark:border-slate-700"
    >
      <button
        v-for="item in tabs"
        :key="item.key"
        type="button"
        class="px-3 py-2 -mb-px text-sm bg-transparent rounded-none !border-x-0 !border-t-0 border-b-2"
        :class="
          tab === item.key
            ? 'border-woot-500 text-woot-600 font-medium'
            : 'border-transparent text-slate-500'
        "
        @click="tab = item.key"
      >
        {{ item.label }}
      </button>
    </nav>

    <ClientPaymentsList v-if="tab === 'payments'" embedded />
    <ClientDeadlinesPanel v-else-if="tab === 'deadlines'" />

    <p v-else-if="loading" class="text-sm text-slate-500">
      {{ t('LOADING') }}
    </p>

    <!-- Tablero cliente × obligación -->
    <template v-else-if="tab === 'board'">
      <div v-if="countItems.length" class="flex flex-wrap gap-2 mb-3">
        <span
          v-for="item in countItems"
          :key="item.state"
          class="px-2 py-0.5 text-xs border rounded"
          :class="stateClass(item.state)"
        >
          {{ t(`STATE.${item.state}`) }}: {{ item.count }}
        </span>
      </div>
      <p v-if="!board.clients.length" class="text-sm text-slate-500">
        {{ t('EMPTY') }}
      </p>
      <div v-else class="overflow-x-auto">
        <table class="text-sm border-collapse min-w-full">
          <thead>
            <tr class="text-xs text-left text-slate-500">
              <th class="sticky left-0 py-2 pr-3 bg-white dark:bg-slate-900">
                {{ t('CLIENT') }}
              </th>
              <th
                v-for="type in board.types"
                :key="type.id"
                class="px-2 py-2 font-medium min-w-[8rem]"
              >
                {{ type.name }}
              </th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="client in board.clients"
              :key="client.key"
              class="border-t border-slate-100 dark:border-slate-800"
            >
              <td class="sticky left-0 py-2 pr-3 bg-white dark:bg-slate-900">
                <button
                  type="button"
                  class="p-0 font-medium text-left bg-transparent text-woot-600 hover:underline"
                  @click="openClient(client)"
                >
                  {{ client.name }}
                </button>
                <div v-if="client.user" class="text-xs text-slate-500">
                  {{ client.user }}
                </div>
              </td>
              <td v-for="type in board.types" :key="type.id" class="px-2 py-1">
                <div
                  v-if="client.cells[type.id]"
                  class="relative flex items-center gap-1"
                >
                  <button
                    type="button"
                    class="flex-1 px-2 py-1 text-xs text-left border rounded"
                    :class="stateClass(client.cells[type.id].state)"
                    :title="t('CLICK_HINT')"
                    :data-test="`cell-${client.key}-${type.id}`"
                    @click="toggle(client.cells[type.id])"
                  >
                    {{ t(`STATE.${client.cells[type.id].state}`) }} ·
                    {{ shortDate(client.cells[type.id].due_on) }}
                  </button>
                  <button
                    type="button"
                    class="px-1 text-xs bg-transparent text-slate-500"
                    @click="openMenu(`${client.key}-${type.id}`)"
                  >
                    <fluent-icon icon="more-horizontal" size="14" />
                  </button>
                  <div
                    v-if="menu === `${client.key}-${type.id}`"
                    class="absolute right-0 z-10 flex flex-col p-1 bg-white border rounded shadow top-full dark:bg-slate-800 border-slate-200"
                  >
                    <button
                      v-for="status in ['done', 'not_applicable', 'pending']"
                      :key="status"
                      type="button"
                      class="px-2 py-1 text-xs text-left bg-transparent hover:bg-slate-50 dark:hover:bg-slate-700 whitespace-nowrap"
                      @click="mark(client.cells[type.id], status)"
                    >
                      {{ t(`MARK.${status}`) }}
                    </button>
                  </div>
                </div>
                <span v-else class="text-xs text-slate-300">—</span>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </template>

    <!-- Documentos del mes -->
    <template v-else>
      <p v-if="!docs.length" class="text-sm text-slate-500">
        {{ t('DOCS.EMPTY') }}
      </p>
      <div
        v-for="client in docs"
        :key="client.key"
        class="p-3 mb-2 border rounded-lg border-slate-200 dark:border-slate-700"
      >
        <div class="flex items-center gap-2 mb-1">
          <span class="text-sm font-medium">{{ client.name }}</span>
          <router-link
            v-if="client.case_id"
            :to="{
              name: 'gestorTickets_detail',
              params: { id: client.case_id },
            }"
            class="text-xs text-woot-600"
          >
            {{ t('DOCS.OPEN_CASE') }}
          </router-link>
        </div>
        <div class="flex flex-wrap gap-2">
          <span
            v-for="doc in client.docs"
            :key="doc.id"
            class="px-2 py-0.5 text-xs border rounded"
            :class="stateClass(doc.state)"
          >
            {{ doc.name }} · {{ t(`DOC_STATE.${doc.state}`) }}
          </span>
        </div>
      </div>
    </template>

    <!-- Asignar en bloque -->
    <woot-modal v-if="assign" show :on-close="() => (assign = null)">
      <div class="flex flex-col gap-3 p-6">
        <h3 class="m-0 text-lg font-semibold">{{ t('ASSIGN.TITLE') }}</h3>
        <p v-if="!assign.types.length" class="m-0 text-sm text-slate-500">
          {{ t('ASSIGN.NO_TYPES') }}
          <router-link :to="{ name: 'obligation_types' }" class="text-woot-600">
            {{ t('ASSIGN.GO_TYPES') }}
          </router-link>
        </p>
        <div v-else>
          <span class="text-sm font-medium">{{ t('ASSIGN.WHICH') }}</span>
          <label
            v-for="type in assign.types"
            :key="type.id"
            class="flex items-center gap-2 text-sm"
          >
            <input v-model="assign.typeIds" type="checkbox" :value="type.id" />
            {{ type.name }}
          </label>
        </div>
        <div>
          <span class="text-sm font-medium">{{ t('ASSIGN.CLIENTS') }}</span>
          <input
            v-model="assign.q"
            type="search"
            class="!mb-1"
            :placeholder="t('ASSIGN.SEARCH')"
            @input="searchOrgs"
          />
          <div class="overflow-y-auto max-h-48">
            <label
              v-for="org in assign.results"
              :key="org.id"
              class="flex items-center gap-2 text-sm"
            >
              <input v-model="assign.orgIds" type="checkbox" :value="org.id" />
              {{ org.name }}
            </label>
          </div>
        </div>
        <label class="text-sm">
          {{ t('ASSIGN.USER') }}
          <select v-model="assign.userId">
            <option value="">{{ t('ASSIGN.USER_OWNER') }}</option>
            <option v-for="agent in agents" :key="agent.id" :value="agent.id">
              {{ agent.name }}
            </option>
          </select>
        </label>
        <div class="flex justify-end gap-2">
          <woot-button variant="clear" @click="assign = null">
            {{ t('CANCEL') }}
          </woot-button>
          <woot-button
            :disabled="!assign.typeIds.length || !assign.orgIds.length || busy"
            :is-loading="busy"
            @click="saveAssign"
          >
            {{ t('ASSIGN.SAVE') }}
          </woot-button>
        </div>
      </div>
    </woot-modal>
  </div>
</template>
