<!--
  Plan-Agenda-Citas (Agenda avanzada) — Horarios del equipo: por persona, sus tramos de cada día y sus excepciones
  (vacaciones, festivos, un día con otro horario). Las citas solo caen dentro.
-->
<script>
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import AppointmentTypesAPI from 'dashboard/api/appointmentTypes';

const DAYS = ['1', '2', '3', '4', '5', '6', '7'];

export default {
  name: 'TeamSchedules',
  props: {
    schedules: { type: Array, default: () => [] },
    canEdit: { type: Boolean, default: false },
  },
  emits: ['saved'],
  data() {
    return {
      userId: '',
      weekly: {},
      exceptions: [],
      days: DAYS,
      saving: false,
    };
  },
  computed: {
    ...mapGetters({ users: 'agents/getAgents' }),
  },
  watch: {
    userId() {
      const found = this.schedules.find(
        s => String(s.user_id) === String(this.userId)
      );
      this.weekly = JSON.parse(JSON.stringify((found && found.weekly) || {}));
      this.exceptions = JSON.parse(
        JSON.stringify((found && found.exceptions) || [])
      );
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`APPOINTMENT_TYPES.TEAM.${key}`, params);
    },
    ranges(day) {
      return this.weekly[day] || [];
    },
    addRange(day) {
      this.$set(this.weekly, day, [...this.ranges(day), ['09:00', '14:00']]);
    },
    removeRange(day, index) {
      const list = [...this.ranges(day)];
      list.splice(index, 1);
      this.$set(this.weekly, day, list);
    },
    setTime(day, index, part, value) {
      const list = this.ranges(day).map(r => [...r]);
      list[index][part] = value;
      this.$set(this.weekly, day, list);
    },
    addException() {
      const today = new Date().toISOString().slice(0, 10);
      this.exceptions.push({ from: today, to: today, note: '' });
    },
    async save() {
      this.saving = true;
      try {
        await AppointmentTypesAPI.saveSchedules([
          {
            user_id: this.userId,
            weekly: this.weekly,
            exceptions: this.exceptions,
          },
        ]);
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
    <label class="text-sm">
      {{ t('PERSON') }}
      <select v-model="userId" class="!mb-0 !w-auto">
        <option value="" />
        <option v-for="user in users" :key="user.id" :value="user.id">
          {{ user.name }}
        </option>
      </select>
    </label>
    <template v-if="userId">
      <div
        v-for="day in days"
        :key="day"
        class="flex flex-wrap items-center gap-2 py-1 text-sm border-b border-slate-50 dark:border-slate-700"
      >
        <span class="w-24 font-medium">{{ t(`DAYS.${day}`) }}</span>
        <span v-if="!ranges(day).length" class="text-xs text-slate-400">
          {{ t('OFF') }}
        </span>
        <span
          v-for="(range, i) in ranges(day)"
          :key="i"
          class="flex items-center gap-1"
        >
          <input
            type="time"
            class="!mb-0 !w-28"
            :value="range[0]"
            :disabled="!canEdit"
            @change="setTime(day, i, 0, $event.target.value)"
          />
          <input
            type="time"
            class="!mb-0 !w-28"
            :value="range[1]"
            :disabled="!canEdit"
            @change="setTime(day, i, 1, $event.target.value)"
          />
          <woot-button
            v-if="canEdit"
            size="tiny"
            variant="clear"
            color-scheme="alert"
            icon="dismiss"
            @click="removeRange(day, i)"
          />
        </span>
        <button
          v-if="canEdit"
          type="button"
          class="text-xs text-woot-600"
          @click="addRange(day)"
        >
          {{ t('ADD_RANGE') }}
        </button>
      </div>
      <h3 class="m-0 mt-2 text-sm font-semibold">{{ t('EXCEPTIONS') }}</h3>
      <div
        v-for="(row, i) in exceptions"
        :key="i"
        class="flex flex-wrap items-center gap-2 text-sm"
      >
        <input v-model="row.from" type="date" class="!mb-0 !w-40" />
        <input v-model="row.to" type="date" class="!mb-0 !w-40" />
        <input
          v-model="row.note"
          type="text"
          class="!mb-0 !w-48"
          :placeholder="t('NOTE')"
        />
        <woot-button
          size="tiny"
          variant="clear"
          color-scheme="alert"
          icon="dismiss"
          @click="exceptions.splice(i, 1)"
        />
      </div>
      <div class="flex gap-2">
        <woot-button
          v-if="canEdit"
          size="small"
          variant="smooth"
          @click="addException"
        >
          {{ t('ADD_EXCEPTION') }}
        </woot-button>
        <woot-button
          v-if="canEdit"
          size="small"
          :is-loading="saving"
          @click="save"
        >
          {{ $t('APPOINTMENT_TYPES.SAVE') }}
        </woot-button>
      </div>
    </template>
  </div>
</template>
