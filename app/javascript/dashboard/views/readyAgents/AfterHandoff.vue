<!--
  Lo que tienen igual los tres agentes listos después de pasarlo o agendar (Functions::Extras):
  el plazo para que alguien le escriba (attend_hours, Motor2::AttendClock) y el recordatorio de la cita
  (appointment_notice, Motor2::AppointmentNotice). v-model: los settings del agente.
-->
<script>
import TemplateEye from './TemplateEye.vue';
import AttendHours from './AttendHours.vue';

export default {
  name: 'AfterHandoff',
  components: { TemplateEye, AttendHours },
  model: { prop: 'value', event: 'input' },
  props: {
    value: { type: Object, required: true },
    templates: { type: Array, default: () => [] },
    // ¿Agenda citas? (si no, no se enseña el recordatorio de la cita).
    appointments: { type: Boolean, default: false },
    // Las bandejas del agente o de la campaña: con escalamiento, ese manda sobre el plazo (AttendHours).
    inboxIds: { type: Array, default: () => [] },
  },
  emits: ['input'],
  computed: {
    notice() {
      return this.value.appointment_notice || { on: false, template: '' };
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`READY_AGENTS.FIELDS.${key}`, params);
    },
    set(field, val) {
      this.$emit('input', { ...this.value, [field]: val });
    },
    setNotice(field, val) {
      this.set('appointment_notice', { ...this.notice, [field]: val });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <AttendHours
      :value="value.attend_hours || 0"
      :inbox-ids="inboxIds"
      @input="set('attend_hours', $event)"
    />
    <template v-if="appointments">
      <label class="flex items-start gap-2 text-sm">
        <input
          type="checkbox"
          class="!m-0 mt-1"
          :checked="notice.on"
          @change="setNotice('on', $event.target.checked)"
        />
        {{ t('APPOINTMENT_NOTICE') }}
      </label>
      <label v-if="notice.on && templates.length" class="block">
        <span class="field-label">{{ t('APPOINTMENT_NOTICE_TEMPLATE') }}</span>
        <select
          :value="notice.template || ''"
          @change="setNotice('template', $event.target.value)"
        >
          <option value="">{{ t('NO_TEMPLATE') }}</option>
          <option v-for="tpl in templates" :key="tpl" :value="tpl">
            {{ tpl }}
          </option>
        </select>
      </label>
      <TemplateEye
        v-if="notice.on && notice.template"
        :key="notice.template"
        :name="notice.template"
      />
      <!-- Sin plantilla, pasadas 24 h el recordatorio no sale (Motor2::LateMessage): se avisa a quien atiende la cita. -->
      <p
        v-if="notice.on && templates.length && !notice.template"
        class="m-0 text-xs text-amber-700"
      >
        {{ t('APPOINTMENT_NOTICE_NO_TEMPLATE') }}
      </p>
    </template>
  </div>
</template>
