<!--
  Campaña con IA — a quién se pasa: al agente de la bandeja o a una persona o equipo. En Ofrecer sale en «Cuando le
  interesa» (lo paso a alguien, cotizar) o, con cita o compra en línea, en «Cómo platica» (si pide una persona).
  .sync: brief (relay agent|person, relay_user_id, relay_team_id)
-->
<script>
export default {
  name: 'RelayPicker',
  props: {
    brief: { type: Object, required: true },
    users: { type: Array, default: () => [] },
    teams: { type: Array, default: () => [] },
    title: { type: String, default: '' },
  },
  emits: ['update:brief'],
  methods: {
    set(changes) {
      this.$emit('update:brief', { ...this.brief, ...changes });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-1" data-test="relay-picker">
    <span class="field-label">{{ title }}</span>
    <label
      v-for="value in ['agent', 'person']"
      :key="value"
      class="flex items-center gap-2 mb-0 text-sm"
    >
      <input
        type="radio"
        class="!m-0"
        :value="value"
        :checked="(brief.relay || 'agent') === value"
        @change="set({ relay: value })"
      />
      {{ $t(`CAMPAIGNS2.OFFER.RELAY_CHOICES.${value}`) }}
    </label>
    <div
      v-if="brief.relay === 'person'"
      class="grid grid-cols-1 gap-2 sm:grid-cols-2"
    >
      <select
        :value="brief.relay_user_id"
        class="!mb-0"
        @change="set({ relay_user_id: $event.target.value })"
      >
        <option value="">{{ $t('CAMPAIGNS2.OFFER.NOBODY') }}</option>
        <option v-for="u in users" :key="u.id" :value="u.id">
          {{ u.name }}
        </option>
      </select>
      <select
        :value="brief.relay_team_id"
        class="!mb-0"
        @change="set({ relay_team_id: $event.target.value })"
      >
        <option value="">{{ $t('CAMPAIGNS2.OFFER.NO_TEAM') }}</option>
        <option v-for="team in teams" :key="team.id" :value="team.id">
          {{ team.name }}
        </option>
      </select>
    </div>
  </div>
</template>
