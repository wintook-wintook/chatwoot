<!--
  Plan-Agenda-Citas — «Agenda con un tipo de cita» en los agentes: con un tipo, quién atiende, cuánto dura, la modalidad
  y las reglas salen de Catálogos › Tipos de cita (y estos campos del agente ya no se usan). Vacío = sus campos de siempre.
  v-model: el id del tipo ('' = ninguno).
-->
<script>
import AppointmentTypesAPI from 'dashboard/api/appointmentTypes';

export default {
  name: 'AppointmentTypePicker',
  props: {
    value: { type: [String, Number], default: '' },
  },
  emits: ['input'],
  data() {
    return { types: [] };
  },
  computed: {
    chosen() {
      return this.types.find(t => String(t.id) === String(this.value));
    },
  },
  mounted() {
    AppointmentTypesAPI.list()
      .then(({ data }) => {
        this.types = data.appointment_types.filter(t => t.active);
      })
      .catch(() => {});
  },
  methods: {
    t(key, params) {
      return this.$t(`APPOINTMENT_TYPES.PICKER.${key}`, params);
    },
  },
};
</script>

<template>
  <label class="flex flex-col gap-1 text-sm">
    <span class="field-label !mb-0">{{ t('LABEL') }}</span>
    <select
      :value="value || ''"
      class="!mb-0"
      @change="$emit('input', $event.target.value)"
    >
      <option value="">{{ t('NONE') }}</option>
      <option v-for="type in types" :key="type.id" :value="type.id">
        {{ type.name }}
      </option>
    </select>
    <span class="text-xs text-slate-500">
      {{ chosen ? t('HINT_ON', { minutes: chosen.minutes }) : t('HINT_OFF') }}
    </span>
  </label>
</template>
