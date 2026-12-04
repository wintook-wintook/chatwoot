<!--
  Ficha de la organización › «Pagos del cliente» (Plan-Organizador-Sectores F2 · C-PAGO-CLI): lo que tiene que pagar
  (p. ej. sus impuestos con su línea de captura), con fecha límite. Lo ve y lo paga en su portal subiendo su
  comprobante; aquí se confirma o se le regresa. Sin la capacidad no se muestra.
-->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import ClientPaymentsAPI from 'dashboard/api/clientPayments';
import PaymentItem from './PaymentItem.vue';

const T = 'CLIENT_PAYMENTS';
const blank = () => ({
  concept: '',
  amount: '',
  due_on: '',
  note: '',
  user_id: '',
  contact_id: '',
});

export default {
  name: 'ClientPaymentsCard',
  components: { PaymentItem },
  props: {
    organizationId: { type: Number, required: true },
    contacts: { type: Array, default: () => [] },
    canEdit: { type: Boolean, default: false },
  },
  data() {
    return {
      payments: [],
      form: null,
      file: null,
      saving: false,
      showClosed: false,
    };
  },
  computed: {
    ...mapGetters({
      agents: 'agents/getAgents',
      accountId: 'getCurrentAccountId',
      hasCapability: 'accounts/hasCapability',
    }),
    enabled() {
      return this.hasCapability(this.accountId, 'client_payments');
    },
    visible() {
      return this.showClosed
        ? this.payments
        : this.payments.filter(p => ['pending', 'reported'].includes(p.status));
    },
    hiddenCount() {
      return this.payments.length - this.visible.length;
    },
  },
  watch: { organizationId: 'load' },
  mounted() {
    if (!this.enabled) return;
    this.$store.dispatch('agents/get').catch(() => {});
    this.load();
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    async load() {
      try {
        const { data } = await ClientPaymentsAPI.list({
          organization_id: this.organizationId,
        });
        this.payments = data.payments;
      } catch (e) {
        useAlert(this.t('LOAD_ERROR'));
      }
    },
    startNew() {
      this.form = blank();
      this.file = null;
    },
    pickFile(event) {
      this.file = event.target.files[0] || null;
    },
    async save() {
      if (!this.form.concept.trim() || !this.form.due_on) {
        useAlert(this.t('NEED_FIELDS'));
        return;
      }
      this.saving = true;
      try {
        await ClientPaymentsAPI.create({
          ...this.form,
          organization_id: this.form.contact_id ? '' : this.organizationId,
          attachment: this.file,
        });
        useAlert(this.t('SAVED'));
        this.form = null;
        this.load();
      } catch (e) {
        useAlert(
          (e.response && e.response.data && e.response.data.error) ||
            this.t('SAVE_ERROR')
        );
      } finally {
        this.saving = false;
      }
    },
  },
};
</script>

<template>
  <section
    v-if="enabled"
    class="flex flex-col gap-3"
    data-test="client-payments-card"
  >
    <div class="flex items-center justify-between gap-2">
      <h3 class="m-0 text-sm font-semibold text-slate-800 dark:text-slate-100">
        {{ t('CARD_TITLE') }}
      </h3>
      <woot-button
        v-if="canEdit && !form"
        size="tiny"
        variant="smooth"
        @click="startNew"
      >
        {{ t('NEW') }}
      </woot-button>
    </div>
    <p class="m-0 text-xs text-slate-500">{{ t('CARD_HINT') }}</p>

    <div
      v-if="form"
      class="grid gap-2 p-3 border rounded-lg sm:grid-cols-2 border-slate-200 dark:border-slate-700"
    >
      <label class="text-xs sm:col-span-2">
        {{ t('FORM.CONCEPT') }}
        <input
          v-model="form.concept"
          maxlength="200"
          class="!mb-0"
          :placeholder="t('FORM.CONCEPT_PLACEHOLDER')"
        />
      </label>
      <label class="text-xs">
        {{ t('FORM.AMOUNT') }}
        <input
          v-model="form.amount"
          type="number"
          min="0"
          step="0.01"
          class="!mb-0"
        />
      </label>
      <label class="text-xs">
        {{ t('FORM.DUE_ON') }}
        <input v-model="form.due_on" type="date" class="!mb-0" />
      </label>
      <label class="text-xs sm:col-span-2">
        {{ t('FORM.NOTE') }}
        <textarea
          v-model="form.note"
          rows="2"
          maxlength="1000"
          class="!mb-0"
          :placeholder="t('FORM.NOTE_PLACEHOLDER')"
        />
      </label>
      <label class="text-xs">
        {{ t('FORM.CONTACT') }}
        <select v-model="form.contact_id" class="!mb-0">
          <option value="">{{ t('FORM.WHOLE_ORGANIZATION') }}</option>
          <option v-for="c in contacts" :key="c.id" :value="c.id">
            {{ c.name }}
          </option>
        </select>
      </label>
      <label class="text-xs">
        {{ t('FORM.OWNER') }}
        <select v-model="form.user_id" class="!mb-0">
          <option value="">{{ t('FORM.ME') }}</option>
          <option v-for="a in agents" :key="a.id" :value="a.id">
            {{ a.name }}
          </option>
        </select>
      </label>
      <label class="text-xs sm:col-span-2">
        {{ t('FORM.ATTACHMENT') }}
        <input type="file" class="!mb-0 text-xs" @change="pickFile" />
      </label>
      <div class="flex gap-2 sm:col-span-2">
        <woot-button size="small" :is-loading="saving" @click="save">
          {{ t('SAVE') }}
        </woot-button>
        <woot-button
          size="small"
          variant="clear"
          color-scheme="secondary"
          @click="form = null"
        >
          {{ t('CANCEL') }}
        </woot-button>
      </div>
    </div>

    <p v-if="!visible.length && !form" class="m-0 text-sm text-slate-500">
      {{ t('EMPTY') }}
    </p>
    <PaymentItem
      v-for="payment in visible"
      :key="payment.id"
      :payment="payment"
      :can-edit="canEdit"
      @changed="load"
    />
    <button
      v-if="hiddenCount > 0 || showClosed"
      type="button"
      class="self-start text-xs underline bg-transparent text-woot-600"
      @click="showClosed = !showClosed"
    >
      {{ showClosed ? t('HIDE_CLOSED') : t('SHOW_CLOSED', { n: hiddenCount }) }}
    </button>
  </section>
</template>
