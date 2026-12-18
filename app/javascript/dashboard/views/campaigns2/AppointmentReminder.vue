<!--
  Campaña con Vendedor IA · Ofrecer y Reactivar con objetivo «cita» — el recordatorio de la cita
  (TrackingCampaigns::AppointmentReminder): un día antes (o 2 h antes si es el mismo día). Con la ventana abierta, la IA
  lo escribe al momento o un mensaje fijo (MessageChoice, con «Redactar con Dali»); pasadas 24 h, la plantilla del aviso
  de la cita que elijas aquí. .sync: brief (brief.appointment_reminder) · attend (settings.appointment_notice.on).
  2026-12-15: todo el recordatorio en un solo lugar (antes la casilla estaba en «Cuando le interesa»). Con tipo de cita,
  SI y CUÁNDO lo decide el tipo (Booking::Reminder): aquí solo se dice y se elige qué dice.
-->
<script>
import MessageChoice from './MessageChoice.vue';
import NoticeTemplateVars from './NoticeTemplateVars.vue';
import { sampleValues } from './campaignFlow';
import TemplateEye from '../readyAgents/TemplateEye.vue';
import AppointmentTypesAPI from 'dashboard/api/appointmentTypes';

export default {
  name: 'AppointmentReminder',
  components: { MessageChoice, NoticeTemplateVars, TemplateEye },
  props: {
    brief: { type: Object, required: true },
    isWhatsapp: { type: Boolean, default: false },
    templates: { type: Array, default: () => [] },
    // Las plantillas con su texto ({ name, body }), para elegir de dónde sale cada variable.
    templateObjects: { type: Array, default: () => [] },
    campaignId: { type: Number, default: null },
    save: { type: Function, default: null },
    attend: { type: Object, default: null },
  },
  emits: ['update:brief', 'update:attend'],
  data() {
    return { types: [] };
  },
  computed: {
    settings() {
      return (this.attend && this.attend.settings) || {};
    },
    typeId() {
      return this.settings.appointment_type_id || '';
    },
    type() {
      return this.types.find(t => String(t.id) === String(this.typeId));
    },
    // Con tipo, lo decide el tipo; sin tipo, la casilla.
    on() {
      if (this.typeId) return !!this.type && this.typeReminder;
      return (this.settings.appointment_notice || { on: true }).on !== false;
    },
    // «Pedir que confirme» solo corre con Agenda avanzada (Booking::AfterBooking).
    pro() {
      return this.$store.getters['accounts/hasCapability'](
        Number(this.$route.params.accountId),
        'booking_pro'
      );
    },
    typeReminder() {
      return !!this.type && (this.type.reminder || {}).on !== false;
    },
    typeLine() {
      if (!this.type) return '';
      if (this.type.rules && this.type.rules.confirm && this.pro)
        return this.t('BY_TYPE_CONFIRM', { type: this.type.name });
      if (!this.typeReminder)
        return this.t('BY_TYPE_OFF', { type: this.type.name });
      return this.t('BY_TYPE', {
        type: this.type.name,
        hours: (this.type.reminder || {}).hours_before || 24,
      });
    },
    samples() {
      const sample = key => this.$t(`CAMPAIGNS2.FLOW.SOURCES_SAMPLE.${key}`);
      return {
        ...sampleValues(this.brief),
        appointment_date: sample('appointment_date'),
        appointment_with: sample('appointment_with'),
        appointment_place:
          (this.type && this.type.location) || sample('appointment_place'),
        appointment_link: 'https://meet.google.com/…',
      };
    },
    config() {
      return {
        ai: true,
        text: '',
        template: '',
        ...(this.brief.appointment_reminder || {}),
      };
    },
  },
  mounted() {
    if (!this.typeId) return;
    AppointmentTypesAPI.list()
      .then(({ data }) => {
        this.types = data.appointment_types || [];
      })
      .catch(() => {});
  },
  methods: {
    setOn(value) {
      const notice = this.settings.appointment_notice || {};
      this.$emit('update:attend', {
        ...this.attend,
        settings: {
          ...this.settings,
          appointment_notice: { ...notice, on: value },
        },
      });
    },
    t(key, params) {
      return this.$t(`CAMPAIGNS2.APPOINTMENT_REMINDER.${key}`, params);
    },
    set(field, value) {
      this.$emit('update:brief', {
        ...this.brief,
        appointment_reminder: { ...this.config, [field]: value },
      });
    },
  },
};
</script>

<template>
  <section
    class="flex flex-col gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-700"
  >
    <div>
      <p class="m-0 text-sm font-semibold">{{ t('TITLE') }}</p>
      <p v-if="!typeId" class="m-0 text-xs text-slate-500">{{ t('HINT') }}</p>
    </div>
    <!-- Con tipo de cita: lo decide el tipo -->
    <p
      v-if="typeId"
      class="p-2 m-0 text-xs rounded-md bg-slate-50 text-slate-700 dark:bg-slate-800 dark:text-slate-200"
      data-test="reminder-by-type"
    >
      {{ typeLine || t('BY_TYPE_LOADING') }}
    </p>
    <!-- Sin tipo: se prende o se apaga aquí -->
    <label
      v-else-if="attend"
      class="flex items-start gap-2 mb-0 text-sm"
      data-test="reminder-on"
    >
      <input
        type="checkbox"
        class="!m-0 mt-1"
        :checked="on"
        @change="setOn($event.target.checked)"
      />
      {{ t('ON') }}
    </label>
    <MessageChoice
      v-if="on"
      :value="config.text"
      :ai="config.ai !== false"
      :placeholder="t('PLACEHOLDER')"
      :ai-hint="t('AI_HINT')"
      :fixed-hint="t('FIXED_HINT')"
      :maxlength="600"
      :dali="{
        target: 'reminder',
        extra: { kind: 'appointment', pending: false },
      }"
      :campaign-id="campaignId"
      :save="save"
      @update:value="set('text', $event)"
      @update:ai="set('ai', $event)"
    />
    <label v-if="on && isWhatsapp" class="block">
      <span class="field-label">{{ t('TEMPLATE') }}</span>
      <span class="flex items-center gap-2">
        <select
          :value="config.template"
          class="!mb-0"
          @change="set('template', $event.target.value)"
        >
          <option value="">{{ t('NO_TEMPLATE') }}</option>
          <option v-for="name in templates" :key="name" :value="name">
            {{ name }}
          </option>
        </select>
        <TemplateEye
          v-if="config.template"
          :key="config.template"
          :name="config.template"
        />
      </span>
      <span class="block text-[11px] text-slate-500">
        {{ t('TEMPLATE_HINT') }}
      </span>
    </label>
    <NoticeTemplateVars
      v-if="on && isWhatsapp"
      kind="appointment"
      :name="config.template"
      :templates="templateObjects"
      :value="config.template_vars"
      :samples="samples"
      @input="set('template_vars', $event)"
    />
  </section>
</template>
