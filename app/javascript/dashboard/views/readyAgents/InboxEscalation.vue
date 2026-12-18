<!--
  «Si nadie le contesta» (2026-12-15): el agente o la campaña ya no tiene su propio plazo; hereda el escalamiento de su
  bandeja (Ajustes › Bandejas › la bandeja › Escalamiento). Aquí solo se dice, por bandeja, si lo tiene (con sus tiempos)
  o no. No se cambia desde aquí: lo cambia el Administrador en la bandeja. Motor2::AttendClock.
  inboxIds: las bandejas del agente o de la campaña.
-->
<script>
export default {
  name: 'InboxEscalation',
  props: {
    inboxIds: { type: Array, default: () => [] },
  },
  computed: {
    ids() {
      return this.inboxIds.map(Number).filter(Boolean);
    },
    rows() {
      const all = this.$store.getters['inboxes/getInboxes'] || [];
      return all
        .filter(inbox => this.ids.includes(inbox.id))
        .map(inbox => ({
          inbox,
          escalation:
            (inbox.auto_assignment_config &&
              inbox.auto_assignment_config.escalation) ||
            {},
        }));
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`READY_AGENTS.FIELDS.${key}`, params);
    },
    text(row) {
      if (!row.escalation.enabled)
        return this.t('ESCALATION_OFF', { inbox: row.inbox.name });
      return this.t('ESCALATION_ON', {
        inbox: row.inbox.name,
        one: row.escalation.level1_minutes || 15,
        two: row.escalation.level2_minutes || 45,
      });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-1" data-test="inbox-escalation">
    <span class="field-label !mb-0">{{ t('ESCALATION_TITLE') }}</span>
    <p v-if="!rows.length" class="m-0 text-xs text-slate-500">
      {{ t('ESCALATION_NO_INBOX') }}
    </p>
    <p
      v-for="row in rows"
      :key="row.inbox.id"
      class="p-2 m-0 text-xs rounded-md"
      :class="
        row.escalation.enabled
          ? 'bg-green-50 text-green-800 dark:bg-green-900/20 dark:text-green-200'
          : 'bg-slate-50 text-slate-600 dark:bg-slate-800 dark:text-slate-300'
      "
      :data-test="`escalation-${row.escalation.enabled ? 'on' : 'off'}`"
    >
      {{ row.escalation.enabled ? '🔔' : '⚪' }} {{ text(row) }}
    </p>
  </div>
</template>
