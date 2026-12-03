<!--
  Vencimientos del cliente (va con Obligaciones): su e.firma, su CSD y lo que se le vence (poder, licencia…).
    · Con `organizationId` (ficha de la organización › Vencimientos): los suyos; agregar, renovar y quitar.
    · Sin él (Clientes › Obligaciones › Vencimientos): los de todos los clientes, lo que vence primero arriba.
  Subiendo el .cer (la parte pública) se llenan solos la fecha, el RFC y el número. Nunca se pide el .key ni la
  contraseña. Avisos: 60, 30 y 7 días antes y el día (ClientDeadlines::Notices).
-->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import ClientDeadlinesAPI from 'dashboard/api/clientDeadlines';

const T = 'OBLIGATIONS.DEADLINES';
const KINDS = ['efirma', 'csd', 'other'];
const STATE_CLASSES = {
  expired: 'text-red-700 dark:text-red-400',
  soon: 'text-amber-700 dark:text-amber-400',
  ok: 'text-slate-500 dark:text-slate-400',
};
const blank = () => ({
  id: null,
  kind: '',
  label: '',
  expires_on: '',
  user_id: '',
});

export default {
  name: 'ClientDeadlinesPanel',
  props: {
    organizationId: { type: Number, default: null },
    canEdit: { type: Boolean, default: false },
  },
  data() {
    return {
      deadlines: [],
      loading: true,
      form: null,
      file: null,
      saving: false,
      filter: 'open',
    };
  },
  computed: {
    ...mapGetters({ agents: 'agents/getAgents' }),
    kinds() {
      return KINDS;
    },
    board() {
      return !this.organizationId;
    },
    // En el tablero: «Por vencer y vencidos» (60 días) o todos.
    visible() {
      if (!this.board || this.filter === 'all') return this.deadlines;
      return this.deadlines.filter(d => d.state !== 'ok');
    },
    counts() {
      return ['expired', 'soon', 'ok'].map(state => ({
        state,
        count: this.deadlines.filter(d => d.state === state).length,
      }));
    },
  },
  watch: { organizationId: 'load' },
  mounted() {
    this.$store.dispatch('agents/get').catch(() => {});
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    stateClass(state) {
      return STATE_CLASSES[state];
    },
    when(deadline) {
      const date = new Date(
        `${deadline.expires_on}T12:00:00`
      ).toLocaleDateString('es-MX', {
        day: '2-digit',
        month: '2-digit',
        year: 'numeric',
      });
      if (deadline.state === 'expired') return this.t('EXPIRED', { date });
      return this.t('EXPIRES', { date, days: deadline.days_left });
    },
    async load() {
      this.loading = true;
      try {
        const { data } = await ClientDeadlinesAPI.list(
          this.organizationId ? { organization_id: this.organizationId } : {}
        );
        this.deadlines = data.deadlines;
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      } finally {
        this.loading = false;
      }
    },
    startNew() {
      this.form = blank();
      this.file = null;
    },
    renew(deadline) {
      this.form = {
        id: deadline.id,
        kind: deadline.kind,
        label: deadline.label || '',
        expires_on: deadline.expires_on,
        user_id: deadline.user_id || '',
      };
      this.file = null;
    },
    onFile(event) {
      this.file = event.target.files[0] || null;
    },
    async save() {
      if (!this.file && !this.form.expires_on) {
        useAlert(this.t('NEED_FILE_OR_DATE'));
        return;
      }
      this.saving = true;
      const payload = {
        organization_id: this.organizationId,
        kind: this.form.kind,
        label: this.form.kind === 'other' ? this.form.label : '',
        expires_on: this.file ? '' : this.form.expires_on,
        user_id: this.form.user_id,
        certificate: this.file,
      };
      try {
        if (this.form.id)
          await ClientDeadlinesAPI.change(this.form.id, payload);
        else await ClientDeadlinesAPI.create(payload);
        this.form = null;
        await this.load();
        useAlert(this.t('SAVED'));
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('SAVE_ERROR'));
      } finally {
        this.saving = false;
      }
    },
    async remove(deadline) {
      // eslint-disable-next-line no-alert
      if (!window.confirm(this.t('CONFIRM_DELETE', { name: deadline.name })))
        return;
      await ClientDeadlinesAPI.remove(deadline.id);
      this.load();
    },
    openOrganization(deadline) {
      this.$router.push({
        name: 'organization_detail',
        params: {
          accountId: this.$route.params.accountId,
          organizationId: deadline.organization_id,
        },
        query: { tab: 'compliance', sub: 'deadlines' },
      });
    },
  },
};
</script>

<template>
  <section class="flex flex-col gap-3">
    <div class="flex flex-wrap items-center gap-2">
      <p class="flex-1 m-0 text-sm text-slate-600 dark:text-slate-300">
        {{ board ? t('BOARD_HINT') : t('HINT') }}
      </p>
      <template v-if="board">
        <select v-model="filter" class="!mb-0 !w-56">
          <option value="open">{{ t('FILTER.open') }}</option>
          <option value="all">{{ t('FILTER.all') }}</option>
        </select>
      </template>
      <woot-button
        v-else-if="canEdit && !form"
        size="small"
        icon="add"
        @click="startNew"
      >
        {{ t('NEW') }}
      </woot-button>
    </div>

    <div v-if="board && deadlines.length" class="flex flex-wrap gap-2">
      <span
        v-for="item in counts"
        :key="item.state"
        class="px-2 py-0.5 text-xs border rounded border-slate-200 dark:border-slate-700"
        :class="stateClass(item.state)"
      >
        {{ t(`STATE.${item.state}`) }}: {{ item.count }}
      </span>
    </div>

    <!-- Agregar o renovar -->
    <form
      v-if="form"
      class="flex flex-col gap-2 p-3 text-sm border rounded-lg border-woot-200 dark:border-woot-700"
      @submit.prevent="save"
    >
      <p class="m-0 font-medium">
        {{ form.id ? t('RENEW_TITLE') : t('NEW_TITLE') }}
      </p>
      <label>
        {{ t('FILE') }}
        <input
          type="file"
          accept=".cer,.crt,.pem"
          class="!mb-0"
          @change="onFile"
        />
        <span class="block text-xs text-slate-500">{{ t('FILE_HINT') }}</span>
      </label>
      <div class="grid gap-2 sm:grid-cols-2">
        <label>
          {{ t('KIND') }}
          <select v-model="form.kind" class="!mb-0">
            <option value="">{{ t('KIND_AUTO') }}</option>
            <option v-for="kind in kinds" :key="kind" :value="kind">
              {{ t(`KINDS.${kind}`) }}
            </option>
          </select>
        </label>
        <label v-if="form.kind === 'other'">
          {{ t('LABEL') }}
          <input
            v-model="form.label"
            type="text"
            maxlength="80"
            class="!mb-0"
            :placeholder="t('LABEL_PH')"
          />
        </label>
        <label v-if="!file">
          {{ t('DATE') }}
          <input v-model="form.expires_on" type="date" class="!mb-0" />
        </label>
        <label>
          {{ t('OWNER') }}
          <select v-model="form.user_id" class="!mb-0">
            <option value="">{{ t('OWNER_DEFAULT') }}</option>
            <option v-for="agent in agents" :key="agent.id" :value="agent.id">
              {{ agent.name }}
            </option>
          </select>
        </label>
      </div>
      <div class="flex justify-end gap-2">
        <woot-button
          type="button"
          size="small"
          variant="clear"
          color-scheme="secondary"
          @click="form = null"
        >
          {{ t('CANCEL') }}
        </woot-button>
        <woot-button size="small" :is-loading="saving">
          {{ t('SAVE') }}
        </woot-button>
      </div>
    </form>

    <p v-if="loading" class="m-0 text-sm text-slate-500">{{ t('LOADING') }}</p>
    <p v-else-if="!visible.length" class="m-0 text-sm text-slate-500">
      {{ board ? t('BOARD_EMPTY') : t('EMPTY') }}
    </p>
    <div
      v-for="deadline in visible"
      :key="deadline.id"
      class="flex flex-wrap items-start justify-between gap-3 p-3 border rounded-lg border-slate-100 dark:border-slate-700"
    >
      <div class="flex flex-col gap-0.5 text-sm">
        <button
          v-if="board"
          type="button"
          class="p-0 font-medium text-left bg-transparent text-woot-600 dark:text-woot-300 hover:underline"
          @click="openOrganization(deadline)"
        >
          {{ deadline.organization }}
        </button>
        <span class="font-medium">
          {{ deadline.name }}
          <span v-if="deadline.rfc" class="font-normal text-slate-500">
            · {{ deadline.rfc }}
          </span>
        </span>
        <span class="text-xs" :class="stateClass(deadline.state)">
          {{ when(deadline) }}
        </span>
        <span class="text-xs text-slate-500">
          {{ t('OWNER_LINE', { name: deadline.user || '—' }) }}
          <template v-if="deadline.serial">
            · {{ t('SERIAL', { serial: deadline.serial }) }}
          </template>
          <a
            v-if="deadline.certificate"
            :href="deadline.certificate.url"
            class="text-woot-600 hover:underline"
          >
            · {{ deadline.certificate.name }}
          </a>
        </span>
      </div>
      <div v-if="canEdit && !board" class="flex gap-1">
        <woot-button size="tiny" variant="smooth" @click="renew(deadline)">
          {{ t('RENEW') }}
        </woot-button>
        <woot-button
          size="tiny"
          variant="clear"
          color-scheme="alert"
          icon="delete"
          :title="t('DELETE')"
          @click="remove(deadline)"
        />
      </div>
    </div>
  </section>
</template>
