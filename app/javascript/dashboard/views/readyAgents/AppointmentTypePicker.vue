<!--
  Plan-Agenda-Citas — «Agenda con un tipo de cita» en los agentes: con un tipo, quién atiende, cuánto dura, la modalidad
  y las reglas salen de Catálogos › Tipos de cita (y estos campos del agente ya no se usan). Vacío = sus campos de siempre.
  v-model: el id del tipo ('' = ninguno).
  offer (.sync, 2026-12-09): cómo le ofrece la cita — slots (horarios en el chat), link (la liga de la página de reservas)
  o both. La liga solo con un tipo público (Booking::AgentSettings); si no, sale el aviso y vale «horarios».
  2026-12-15: cada opción marca si es la elegida — los tipos llegan después de pintar la lista y, solo con :value, al
  volver a la pestaña se veía vacía aunque el tipo seguía guardado.
-->
<script>
import AppointmentTypesAPI from 'dashboard/api/appointmentTypes';

export default {
  name: 'AppointmentTypePicker',
  props: {
    value: { type: [String, Number], default: '' },
    // null = este agente no pregunta cómo ofrecerla (p. ej. el Vendedor de campaña).
    offer: { type: String, default: null },
  },
  // types: los tipos activos, ya cargados (la campaña dice el nombre del elegido en su resumen).
  emits: ['input', 'update:offer', 'types'],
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
        this.$emit('types', this.types);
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
      <option value="" :selected="!value">{{ t('NONE') }}</option>
      <option
        v-for="type in types"
        :key="type.id"
        :value="type.id"
        :selected="String(type.id) === String(value)"
      >
        {{ type.name }}
      </option>
    </select>
    <span class="text-xs text-slate-500">
      {{ chosen ? t('HINT_ON', { minutes: chosen.minutes }) : t('HINT_OFF') }}
    </span>
    <span
      v-if="chosen && offer !== null"
      class="flex flex-col gap-1 mt-2"
      data-test="appointment-offer"
    >
      <span class="field-label !mb-0">{{ t('OFFER.LABEL') }}</span>
      <label
        v-for="mode in ['slots', 'link', 'both']"
        :key="mode"
        class="flex items-center gap-2 text-sm"
        :class="{ 'opacity-50': mode !== 'slots' && !chosen.public }"
      >
        <input
          type="radio"
          :value="mode"
          :checked="(offer || 'slots') === mode"
          :disabled="mode !== 'slots' && !chosen.public"
          @change="$emit('update:offer', mode)"
        />
        {{ t(`OFFER.${mode.toUpperCase()}`) }}
      </label>
      <span v-if="!chosen.public" class="text-xs text-amber-700">
        {{ t('OFFER.NOT_PUBLIC') }}
      </span>
    </span>
  </label>
</template>
