<!--
  Plan-Agenda-Citas (Agenda avanzada) — cabinas, sillones, consultorios o vehículos: una cita que los necesita no se
  empalma con otra. Guardar manda la lista completa (los que no vienen se quitan o, con citas, se desactivan).
-->
<script>
import { useAlert } from 'dashboard/composables';
import AppointmentTypesAPI from 'dashboard/api/appointmentTypes';

export default {
  name: 'BookingResources',
  props: {
    resources: { type: Array, default: () => [] },
    canEdit: { type: Boolean, default: false },
  },
  emits: ['saved'],
  data() {
    return { rows: JSON.parse(JSON.stringify(this.resources)), saving: false };
  },
  methods: {
    t(key) {
      return this.$t(`APPOINTMENT_TYPES.RESOURCES.${key}`);
    },
    add() {
      this.rows.push({ id: null, name: '', kind: '', active: true });
    },
    async save() {
      this.saving = true;
      try {
        await AppointmentTypesAPI.saveResources(
          this.rows.filter(r => r.name.trim())
        );
        useAlert(this.$t('APPOINTMENT_TYPES.SAVED'));
        this.$emit('saved');
      } catch (error) {
        useAlert(this.$t('APPOINTMENT_TYPES.ERROR'));
      } finally {
        this.saving = false;
      }
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
      {{ t('HINT') }}
    </p>
    <div
      v-for="(row, i) in rows"
      :key="i"
      class="flex flex-wrap items-center gap-2"
    >
      <input
        v-model="row.name"
        type="text"
        class="!mb-0 !w-56"
        :placeholder="t('NAME')"
        :disabled="!canEdit"
      />
      <input
        v-model="row.kind"
        type="text"
        class="!mb-0 !w-48"
        :placeholder="t('KIND')"
        :disabled="!canEdit"
      />
      <label class="flex items-center gap-1 text-xs">
        <input v-model="row.active" type="checkbox" :disabled="!canEdit" />
        {{ $t('APPOINTMENT_TYPES.FIELDS.ACTIVE') }}
      </label>
      <woot-button
        v-if="canEdit"
        size="tiny"
        variant="clear"
        color-scheme="alert"
        icon="dismiss"
        @click="rows.splice(i, 1)"
      />
    </div>
    <div v-if="canEdit" class="flex gap-2">
      <woot-button size="small" variant="smooth" icon="add" @click="add">
        {{ t('ADD') }}
      </woot-button>
      <woot-button size="small" :is-loading="saving" @click="save">
        {{ $t('APPOINTMENT_TYPES.SAVE') }}
      </woot-button>
    </div>
  </div>
</template>
