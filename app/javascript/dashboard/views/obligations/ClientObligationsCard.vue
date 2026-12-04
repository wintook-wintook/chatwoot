<!--
  Ficha de la organización › «Obligaciones y documentos» (Plan-Organizador-Sectores F2):
    · Obligaciones que se le atienden, con su responsable (capacidad «Calendario de obligaciones»).
    · Documentos que manda cada mes o una vez (capacidad «Documentos del cliente»): cada mes se le piden en su portal.
  Sin ninguna de las dos capacidades no se muestra.
-->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import ObligationsAPI from 'dashboard/api/obligations';
import { frequencyText } from './obligationHelpers';

const T = 'OBLIGATIONS';

export default {
  name: 'ClientObligationsCard',
  props: {
    organizationId: { type: Number, required: true },
    contacts: { type: Array, default: () => [] },
    canEdit: { type: Boolean, default: false },
  },
  data() {
    return {
      assignments: [],
      types: [],
      requests: [],
      newType: '',
      newUser: '',
      doc: null,
      busy: false,
    };
  },
  computed: {
    ...mapGetters({
      agents: 'agents/getAgents',
      accountId: 'getCurrentAccountId',
      hasCapability: 'accounts/hasCapability',
    }),
    hasObligations() {
      return this.hasCapability(this.accountId, 'obligations');
    },
    hasDocuments() {
      return this.hasCapability(this.accountId, 'client_documents');
    },
    available() {
      const taken = this.assignments.map(a => a.obligation_type_id);
      return this.types.filter(t => t.active && !taken.includes(t.id));
    },
  },
  watch: { organizationId: 'load' },
  mounted() {
    if (this.hasObligations || this.hasDocuments) {
      this.$store.dispatch('agents/get').catch(() => {});
      this.load();
    }
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    frequencyText(type) {
      return frequencyText(this.$t.bind(this), type);
    },
    async load() {
      const params = { organization_id: this.organizationId };
      try {
        if (this.hasObligations) {
          const [assignments, types] = await Promise.all([
            ObligationsAPI.assignments(params),
            ObligationsAPI.types(),
          ]);
          this.assignments = assignments.data.assignments;
          this.types = types.data.types;
        }
        if (this.hasDocuments) {
          const { data } = await ObligationsAPI.documents(params);
          this.requests = data.requests;
        }
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      }
    },
    async run(request) {
      this.busy = true;
      try {
        await request();
        await this.load();
      } catch (e) {
        useAlert(this.t('SAVE_ERROR'));
      } finally {
        this.busy = false;
      }
    },
    addObligation() {
      if (!this.newType) return;
      this.run(() =>
        ObligationsAPI.assign({
          obligation_type_ids: [this.newType],
          organization_ids: [this.organizationId],
          user_id: this.newUser || undefined,
        })
      );
      this.newType = '';
    },
    setUser(assignment, userId) {
      this.run(() =>
        ObligationsAPI.updateAssignment(assignment.id, {
          user_id: userId || null,
        })
      );
    },
    removeObligation(assignment) {
      this.run(() => ObligationsAPI.removeAssignment(assignment.id));
    },
    typeOf(assignment) {
      return this.types.find(t => t.id === assignment.obligation_type_id);
    },
    newDoc() {
      this.doc = {
        id: null,
        name: '',
        description: '',
        frequency: 'monthly',
        day: 5,
        contact_id: this.contacts.length ? this.contacts[0].id : '',
      };
    },
    editDoc(request) {
      this.doc = { ...request, contact_id: request.contact_id || '' };
    },
    saveDoc() {
      const { id, name, description, frequency, day } = this.doc;
      const payload = {
        organization_id: this.organizationId,
        contact_id: this.doc.contact_id || null,
        name,
        description,
        frequency,
        day,
      };
      this.run(() =>
        id
          ? ObligationsAPI.updateDocument(id, payload)
          : ObligationsAPI.createDocument(payload)
      );
      this.doc = null;
    },
    removeDoc(request) {
      this.run(() => ObligationsAPI.removeDocument(request.id));
    },
  },
};
</script>

<template>
  <section v-if="hasObligations || hasDocuments" data-test="client-obligations">
    <h3
      class="mb-2 text-xs font-semibold tracking-wide uppercase text-slate-500 dark:text-slate-400"
    >
      {{ t('CARD.TITLE') }}
    </h3>

    <!-- Obligaciones -->
    <div v-if="hasObligations" class="mb-4">
      <p v-if="!assignments.length" class="m-0 mb-2 text-sm text-slate-500">
        {{ t('CARD.NO_OBLIGATIONS') }}
      </p>
      <ul class="flex flex-col gap-1 p-0 m-0 mb-2 list-none">
        <li
          v-for="assignment in assignments"
          :key="assignment.id"
          class="flex flex-wrap items-center gap-2 px-3 py-2 text-sm rounded-md bg-slate-25 dark:bg-slate-800"
        >
          <span class="font-medium">{{ assignment.obligation }}</span>
          <span v-if="typeOf(assignment)" class="text-xs text-slate-500">
            {{ frequencyText(typeOf(assignment)) }}
          </span>
          <select
            v-if="canEdit"
            class="!mb-0 !w-44 ml-auto text-xs"
            :value="assignment.user_id || ''"
            @change="setUser(assignment, $event.target.value)"
          >
            <option value="">{{ t('ASSIGN.USER_OWNER') }}</option>
            <option v-for="agent in agents" :key="agent.id" :value="agent.id">
              {{ agent.name }}
            </option>
          </select>
          <span v-else class="ml-auto text-xs text-slate-500">
            {{ assignment.user }}
          </span>
          <woot-button
            v-if="canEdit"
            size="tiny"
            variant="clear"
            color-scheme="secondary"
            icon="dismiss"
            :disabled="busy"
            @click="removeObligation(assignment)"
          />
        </li>
      </ul>
      <div v-if="canEdit && available.length" class="flex flex-wrap gap-2">
        <select v-model="newType" class="!mb-0 !w-64 text-sm">
          <option value="">{{ t('CARD.ADD_OBLIGATION') }}</option>
          <option v-for="type in available" :key="type.id" :value="type.id">
            {{ type.name }}
          </option>
        </select>
        <select v-model="newUser" class="!mb-0 !w-48 text-sm">
          <option value="">{{ t('ASSIGN.USER_OWNER') }}</option>
          <option v-for="agent in agents" :key="agent.id" :value="agent.id">
            {{ agent.name }}
          </option>
        </select>
        <woot-button
          size="small"
          :disabled="!newType || busy"
          @click="addObligation"
        >
          {{ t('CARD.ADD') }}
        </woot-button>
      </div>
    </div>

    <!-- Documentos que manda -->
    <div v-if="hasDocuments">
      <h4 class="m-0 mb-1 text-sm font-semibold">{{ t('CARD.DOCS') }}</h4>
      <p class="m-0 mb-2 text-xs text-slate-500">{{ t('CARD.DOCS_HINT') }}</p>
      <ul class="flex flex-col gap-1 p-0 m-0 mb-2 list-none">
        <li
          v-for="request in requests"
          :key="request.id"
          class="flex flex-wrap items-center gap-2 px-3 py-2 text-sm rounded-md bg-slate-25 dark:bg-slate-800"
        >
          <span class="font-medium">{{ request.name }}</span>
          <span class="text-xs text-slate-500">
            {{
              request.frequency === 'once'
                ? t('CARD.ONCE')
                : t('CARD.MONTHLY', { day: request.day })
            }}
            <template v-if="request.contact"> · {{ request.contact }}</template>
          </span>
          <template v-if="canEdit">
            <woot-button
              class="ml-auto"
              size="tiny"
              variant="clear"
              icon="edit"
              @click="editDoc(request)"
            />
            <woot-button
              size="tiny"
              variant="clear"
              color-scheme="secondary"
              icon="dismiss"
              :disabled="busy"
              @click="removeDoc(request)"
            />
          </template>
        </li>
      </ul>
      <woot-button
        v-if="canEdit && !doc"
        size="small"
        variant="smooth"
        icon="add"
        @click="newDoc"
      >
        {{ t('CARD.ADD_DOC') }}
      </woot-button>
      <div
        v-if="doc"
        class="flex flex-col gap-2 p-3 border rounded-lg border-slate-200 dark:border-slate-700"
      >
        <input
          v-model="doc.name"
          type="text"
          maxlength="200"
          class="!mb-0"
          :placeholder="t('CARD.DOC_NAME')"
        />
        <textarea
          v-model="doc.description"
          rows="2"
          class="!mb-0 text-sm"
          :placeholder="t('CARD.DOC_DESCRIPTION')"
        />
        <div class="flex flex-wrap gap-2">
          <select v-model="doc.frequency" class="!mb-0 !w-40">
            <option value="monthly">{{ t('CARD.FREQ_MONTHLY') }}</option>
            <option value="once">{{ t('CARD.FREQ_ONCE') }}</option>
          </select>
          <label class="flex items-center gap-1 text-sm">
            {{ t('CARD.DAY') }}
            <input
              v-model.number="doc.day"
              type="number"
              min="1"
              max="31"
              class="!mb-0 !w-20"
            />
          </label>
          <select v-model="doc.contact_id" class="!mb-0 !w-48">
            <option value="">{{ t('CARD.FIRST_CONTACT') }}</option>
            <option v-for="c in contacts" :key="c.id" :value="c.id">
              {{ c.name }}
            </option>
          </select>
        </div>
        <div class="flex gap-2">
          <woot-button
            size="small"
            :disabled="!doc.name || busy"
            @click="saveDoc"
          >
            {{ t('SAVE') }}
          </woot-button>
          <woot-button size="small" variant="clear" @click="doc = null">
            {{ t('CANCEL') }}
          </woot-button>
        </div>
      </div>
    </div>
  </section>
</template>
