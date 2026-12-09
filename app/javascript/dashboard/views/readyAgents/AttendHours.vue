<!--
  «Al pasarlo, ¿en cuánto tiempo le debe escribir alguien?» (attend_hours, Motor2::AttendClock), 2026-12-09.
  Si la bandeja tiene escalamiento prendido (Ajustes › Bandejas › la bandeja › Escalamiento), ese manda: el plazo del
  agente no corre ahí (Conversations::Escalation::Settings.on?), para no avisar dos veces. Si TODAS sus bandejas lo
  tienen, el combo no se enseña; si solo algunas, se enseña para las demás.
  v-model: attend_hours (número). inboxIds: las bandejas del agente o de la campaña.
-->
<script>
import { frontendURL } from 'dashboard/helper/URLHelper';

const HOURS = [0, 1, 2, 4, 8];

export default {
  name: 'AttendHours',
  model: { prop: 'value', event: 'input' },
  props: {
    value: { type: Number, default: 0 },
    inboxIds: { type: Array, default: () => [] },
  },
  emits: ['input'],
  computed: {
    hours() {
      return HOURS;
    },
    ids() {
      return this.inboxIds.map(Number).filter(Boolean);
    },
    // Las bandejas del agente con escalamiento prendido, con sus tiempos.
    escalated() {
      const all = this.$store.getters['inboxes/getInboxes'] || [];
      return all
        .filter(inbox => this.ids.includes(inbox.id))
        .map(inbox => ({
          inbox,
          escalation:
            (inbox.auto_assignment_config &&
              inbox.auto_assignment_config.escalation) ||
            {},
        }))
        .filter(row => row.escalation.enabled);
    },
    allEscalated() {
      return this.ids.length > 0 && this.escalated.length === this.ids.length;
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`READY_AGENTS.FIELDS.${key}`, params);
    },
    inboxUrl(inbox) {
      return frontendURL(
        `accounts/${this.$route.params.accountId}/settings/inboxes/${inbox.id}`
      );
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-1">
    <span class="field-label">{{ t('ATTEND_HOURS') }}</span>
    <template v-if="!allEscalated">
      <select
        class="!mb-0"
        data-test="attend-hours"
        :value="value || 0"
        @change="$emit('input', Number($event.target.value))"
      >
        <option v-for="h in hours" :key="h" :value="h">
          {{ h ? t('ATTEND_HOURS_N', { n: h }) : t('ATTEND_OFF') }}
        </option>
      </select>
      <span class="block text-xs text-slate-500">{{ t('ATTEND_HINT') }}</span>
    </template>
    <p
      v-for="row in escalated"
      :key="row.inbox.id"
      class="p-2 m-0 text-xs rounded-md bg-slate-50 text-slate-700 dark:bg-slate-800 dark:text-slate-200"
      data-test="attend-by-inbox"
    >
      {{
        t('ATTEND_BY_INBOX', {
          inbox: row.inbox.name,
          one: row.escalation.level1_minutes || 15,
          two: row.escalation.level2_minutes || 45,
        })
      }}
      <a
        :href="inboxUrl(row.inbox)"
        target="_blank"
        rel="noopener noreferrer"
        class="text-woot-600 hover:underline"
      >
        {{ t('ATTEND_BY_INBOX_LINK') }}
      </a>
    </p>
  </div>
</template>
