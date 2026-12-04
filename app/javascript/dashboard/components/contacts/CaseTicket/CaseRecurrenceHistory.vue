<!--
  Caso › Tareas que se repiten › «Ver historial» de una serie: cómo va (a tiempo, tarde, no hechas, pendientes) y
  cada vez que salió, con su estado. Al presionar una, se abre el historial de esa tarea (evento `openTask`).
-->
<script>
import { describeRecurrence } from 'dashboard/components/recurrence/recurrence';
import { formatDueDay } from 'dashboard/helper/taskDue';

// Fin del día en que vencía: a tiempo si se concluyó a más tardar ese día (como TaskRecurrences::Serializer).
const onTime = task =>
  !task.due_at || new Date(task.completed_at) <= new Date(task.due_at);

export default {
  name: 'CaseRecurrenceHistory',
  props: {
    recurrence: { type: Object, default: null },
    // Las tareas del caso que salieron de esta serie (todas, también las concluidas).
    tasks: { type: Array, default: () => [] },
  },
  emits: ['close', 'openTask'],
  computed: {
    rows() {
      return [...this.tasks].sort((a, b) =>
        String(b.due_at || b.created_at).localeCompare(
          String(a.due_at || a.created_at)
        )
      );
    },
    stats() {
      return this.recurrence?.stats || {};
    },
  },
  methods: {
    when() {
      return describeRecurrence(this.recurrence, this);
    },
    day(iso) {
      return iso ? formatDueDay(iso) : '—';
    },
    seq(n) {
      return n ? `T${String(n).padStart(3, '0')}` : '—';
    },
    state(task) {
      if (task.status === 'pending')
        return {
          text: this.$t('CASE_TICKETS.TASKS.RECURRING.H_PENDING'),
          cls: 'text-woot-600 dark:text-woot-300',
        };
      if (task.status === 'cancelled')
        return {
          text: this.$t('CASE_TICKETS.TASKS.RECURRING.H_CANCELLED'),
          cls: 'text-slate-500',
        };
      return onTime(task)
        ? {
            text: this.$t('CASE_TICKETS.TASKS.RECURRING.H_ON_TIME', {
              date: this.day(task.completed_at),
            }),
            cls: 'text-green-600 dark:text-green-400',
          }
        : {
            text: this.$t('CASE_TICKETS.TASKS.RECURRING.H_LATE', {
              date: this.day(task.completed_at),
            }),
            cls: 'text-amber-600 dark:text-amber-400',
          };
    },
  },
};
</script>

<template>
  <woot-modal :show="!!recurrence" :on-close="() => $emit('close')">
    <woot-modal-header
      v-if="recurrence"
      :header-title="recurrence.title"
      :header-content="when()"
    />
    <div v-if="recurrence" class="flex flex-col gap-3 px-8 pb-6">
      <p class="m-0 text-sm text-slate-600 dark:text-slate-300">
        <span class="text-green-600 dark:text-green-400">
          {{ stats.on_time || 0 }} {{ $t('RECURRING_TASKS.ON_TIME') }}
        </span>
        ·
        <span class="text-amber-600 dark:text-amber-400">
          {{ stats.late || 0 }} {{ $t('RECURRING_TASKS.LATE') }}
        </span>
        ·
        <span class="text-red-600">
          {{ stats.missed || 0 }} {{ $t('RECURRING_TASKS.MISSED') }}
        </span>
        <template v-if="stats.pending">
          · {{ stats.pending }} {{ $t('RECURRING_TASKS.PENDING') }}
        </template>
      </p>
      <p v-if="stats.missed" class="m-0 text-xs text-slate-500">
        {{ $t('CASE_TICKETS.TASKS.RECURRING.H_MISSED_HINT') }}
      </p>
      <p v-if="!rows.length" class="m-0 text-sm text-slate-500">
        {{ $t('CASE_TICKETS.TASKS.RECURRING.H_EMPTY') }}
      </p>
      <ul
        v-else
        class="flex flex-col p-0 m-0 list-none divide-y divide-slate-100 dark:divide-slate-700"
      >
        <li v-for="task in rows" :key="task.id">
          <button
            type="button"
            class="flex items-center w-full gap-4 py-2 text-sm text-left hover:bg-slate-25 dark:hover:bg-slate-700/40"
            @click="$emit('openTask', task)"
          >
            <span class="w-12 font-mono font-semibold text-slate-500">
              {{ seq(task.sequence) }}
            </span>
            <span class="w-32 text-slate-600 dark:text-slate-300">
              {{
                $t('CASE_TICKETS.TASKS.RECURRING.H_DUE', {
                  date: day(task.due_at),
                })
              }}
            </span>
            <span :class="state(task).cls">{{ state(task).text }}</span>
          </button>
        </li>
      </ul>
    </div>
  </woot-modal>
</template>
