<!--
  Campaña con IA · Conseguir prospectos (2026-12-15) — en «La campaña»: qué hace la empresa en corto (offer_what: llena
  {{oferta}}), el gancho para la cita (facts.hook: diagnóstico gratis, 50 % en la primera sesión…) y hasta cuándo vale el
  gancho (valid_until: la campaña termina sola ese día). Sin Catálogo ni cotización. El flyer o la presentación
  acompañan (Imágenes y archivos, o el correo), pero la IA no los ve: lo que importa va escrito aquí y en «Qué sabe».
  .sync: brief (offer_what, facts.hook, valid_until)
-->
<script>
import InfoTip from 'dashboard/components/widgets/InfoTip.vue';

export default {
  name: 'AppointmentsPitch',
  components: { InfoTip },
  props: {
    brief: { type: Object, required: true },
  },
  emits: ['update:brief'],
  computed: {
    facts() {
      return this.brief.facts || {};
    },
  },
  methods: {
    t(key) {
      return this.$t(`CAMPAIGNS2.APPT_FLOW.PITCH.${key}`);
    },
    set(field, value) {
      this.$emit('update:brief', { ...this.brief, [field]: value });
    },
    setHook(value) {
      this.set('facts', { ...this.facts, hook: value });
    },
  },
};
</script>

<template>
  <section
    class="flex flex-col gap-3 p-3 border rounded-md border-slate-100 dark:border-slate-700"
    data-test="appointments-pitch"
  >
    <label class="block mb-0">
      <span class="field-label">
        {{ t('WHAT') }}
        <InfoTip :text="t('WHAT_HINT')" />
      </span>
      <input
        :value="brief.offer_what"
        type="text"
        maxlength="200"
        class="!mb-0"
        :placeholder="t('WHAT_PLACEHOLDER')"
        data-test="appointments-what"
        @input="set('offer_what', $event.target.value)"
      />
    </label>
    <label class="block mb-0">
      <span class="field-label">
        {{ t('HOOK') }}
        <InfoTip :text="t('HOOK_HINT')" />
      </span>
      <input
        :value="facts.hook"
        type="text"
        maxlength="300"
        class="!mb-0"
        :placeholder="t('HOOK_PLACEHOLDER')"
        data-test="appointments-hook"
        @input="setHook($event.target.value)"
      />
    </label>
    <label class="flex flex-wrap items-center gap-2 mb-0">
      <span class="text-sm font-semibold">
        {{ t('VALID_UNTIL') }}
        <InfoTip :text="t('VALID_HINT')" />
      </span>
      <input
        :value="brief.valid_until"
        type="date"
        class="!mb-0 !w-48"
        data-test="appointments-valid"
        @input="set('valid_until', $event.target.value)"
      />
    </label>
    <p class="m-0 text-xs text-slate-500">{{ t('FLYER_NOTE') }}</p>
  </section>
</template>
