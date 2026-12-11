<!--
  Plan-Encuestas — cuándo se manda sola (SurveyTrigger): el evento, sus condiciones (tipo de caso, etapa, días antes,
  bandeja) y cuánto esperar. Edita la lista en su lugar; SurveyEditor la guarda completa.
-->
<script>
/* eslint-disable vue/no-mutating-props -- edita en su lugar la lista (copia) que es de SurveyEditor */
import { mapGetters } from 'vuex';
import AppointmentTypesAPI from 'dashboard/api/appointmentTypes';

export default {
  name: 'SurveyTriggers',
  props: {
    triggers: { type: Array, required: true },
    events: { type: Array, default: () => [] },
    caseTypes: { type: Array, default: () => [] },
    canEdit: { type: Boolean, default: false },
  },
  data() {
    return { appointmentTypes: [] };
  },
  computed: {
    ...mapGetters({ inboxes: 'inboxes/getInboxes' }),
  },
  mounted() {
    AppointmentTypesAPI.list()
      .then(({ data }) => {
        this.appointmentTypes = data.appointment_types;
      })
      .catch(() => {});
  },
  methods: {
    t(key, params) {
      return this.$t(`SURVEYS.${key}`, params);
    },
    add() {
      this.triggers.push({
        event: 'case_closed',
        conditions: {},
        delay_minutes: 0,
        active: true,
      });
    },
    remove(index) {
      this.triggers.splice(index, 1);
    },
    usesCaseType(trigger) {
      return ['case_closed', 'case_stage'].includes(trigger.event);
    },
    columns(trigger) {
      const type = this.caseTypes.find(
        t => t.id === Number(trigger.conditions.case_type_id)
      );
      return type ? type.columns || [] : [];
    },
    setCondition(trigger, key, value) {
      this.$set(trigger, 'conditions', {
        ...trigger.conditions,
        [key]: value === '' ? null : value,
      });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
      {{ t('WHEN.HINT') }}
    </p>
    <p v-if="!triggers.length" class="m-0 text-sm text-slate-500">
      {{ t('WHEN.NONE') }}
    </p>
    <div
      v-for="(trigger, i) in triggers"
      :key="i"
      class="flex flex-col gap-2 p-3 border rounded-lg border-slate-100 dark:border-slate-700"
    >
      <div class="flex items-center gap-2">
        <select v-model="trigger.event" class="!mb-0" :disabled="!canEdit">
          <option v-for="event in events" :key="event" :value="event">
            {{ t(`EVENTS.${event}`) }}
          </option>
        </select>
        <label class="flex items-center gap-1 text-xs">
          <input
            v-model="trigger.active"
            type="checkbox"
            :disabled="!canEdit"
          />
          {{ t('FIELDS.ACTIVE') }}
        </label>
        <woot-button
          v-if="canEdit"
          size="tiny"
          variant="clear"
          color-scheme="alert"
          icon="dismiss"
          @click="remove(i)"
        />
      </div>
      <div class="flex flex-wrap gap-3">
        <label v-if="usesCaseType(trigger)" class="text-xs">
          {{ t('WHEN.CASE_TYPE') }}
          <select
            :value="trigger.conditions.case_type_id || ''"
            class="!mb-0"
            :disabled="!canEdit"
            @change="setCondition(trigger, 'case_type_id', $event.target.value)"
          >
            <option value="">{{ t('WHEN.ANY') }}</option>
            <option v-for="type in caseTypes" :key="type.id" :value="type.id">
              {{ type.name }}
            </option>
          </select>
        </label>
        <label v-if="trigger.event === 'case_stage'" class="text-xs">
          {{ t('WHEN.STAGE') }}
          <select
            :value="trigger.conditions.column_id || ''"
            class="!mb-0"
            :disabled="!canEdit"
            @change="setCondition(trigger, 'column_id', $event.target.value)"
          >
            <option value="">{{ t('WHEN.ANY') }}</option>
            <option
              v-for="column in columns(trigger)"
              :key="column.id"
              :value="column.id"
            >
              {{ column.label }}
            </option>
          </select>
        </label>
        <label v-if="trigger.event === 'contract_renewal'" class="text-xs">
          {{ t('WHEN.DAYS_BEFORE') }}
          <input
            type="number"
            min="1"
            max="180"
            class="!mb-0 !w-24"
            :value="trigger.conditions.days_before || 30"
            :disabled="!canEdit"
            @input="setCondition(trigger, 'days_before', $event.target.value)"
          />
        </label>
        <label v-if="trigger.event === 'conversation_resolved'" class="text-xs">
          {{ t('WHEN.INBOX') }}
          <select
            :value="trigger.conditions.inbox_id || ''"
            class="!mb-0"
            :disabled="!canEdit"
            @change="setCondition(trigger, 'inbox_id', $event.target.value)"
          >
            <option value="">{{ t('WHEN.ANY') }}</option>
            <option v-for="inbox in inboxes" :key="inbox.id" :value="inbox.id">
              {{ inbox.name }}
            </option>
          </select>
        </label>
        <label v-if="trigger.event === 'appointment_held'" class="text-xs">
          {{ t('WHEN.APPOINTMENT_TYPE') }}
          <select
            :value="trigger.conditions.appointment_type_id || ''"
            class="!mb-0"
            :disabled="!canEdit"
            @change="
              setCondition(trigger, 'appointment_type_id', $event.target.value)
            "
          >
            <option value="">{{ t('WHEN.ANY') }}</option>
            <option v-for="at in appointmentTypes" :key="at.id" :value="at.id">
              {{ at.name }}
            </option>
          </select>
        </label>
        <label class="text-xs">
          {{ t('WHEN.DELAY') }}
          <input
            v-model.number="trigger.delay_minutes"
            type="number"
            min="0"
            class="!mb-0 !w-24"
            :disabled="!canEdit"
          />
        </label>
      </div>
    </div>
    <woot-button
      v-if="canEdit"
      variant="smooth"
      icon="add"
      class="self-start"
      @click="add"
    >
      {{ t('WHEN.ADD') }}
    </woot-button>
  </div>
</template>
