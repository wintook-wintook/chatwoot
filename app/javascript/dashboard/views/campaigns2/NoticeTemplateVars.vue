<!--
  Campaña con IA por WhatsApp — las variables de la plantilla de un aviso («Último aviso» y «Antes de su cita»,
  2026-12-17): de dónde sale cada una, como en «Antes del evento» de Invitar. Se guardan en el mismo aviso
  (template_vars, TrackingCampaigns::NoticeVars). Sin variables en la plantilla, no sale nada.
-->
<script>
import TemplateVarRows from './TemplateVarRows.vue';
import { noticeGuess, noticeSources, templateVariables } from './campaignFlow';

export default {
  name: 'NoticeTemplateVars',
  components: { TemplateVarRows },
  props: {
    // 'last_call' | 'appointment'
    kind: { type: String, required: true },
    name: { type: String, default: '' },
    templates: { type: Array, default: () => [] },
    value: { type: Object, default: () => ({}) },
    samples: { type: Object, default: () => ({}) },
  },
  emits: ['input'],
  computed: {
    template() {
      const found = this.templates.find(tpl => tpl.name === this.name);
      return found && templateVariables(found.body).length ? found : null;
    },
    sources() {
      return noticeSources(this.kind);
    },
  },
  methods: {
    guess(variable, index) {
      return noticeGuess(this.kind, variable, index);
    },
    update(rules) {
      this.$emit('input', { ...this.value, [this.name]: rules });
    },
  },
};
</script>

<template>
  <div v-if="template" class="flex flex-col gap-1">
    <span class="text-xs font-medium text-slate-600">
      {{ $t('CAMPAIGNS2.REMINDERS.TEMPLATE_VARS', { name }) }}
    </span>
    <TemplateVarRows
      :key="name"
      :template="template"
      :rules="value[name] || {}"
      :sources="sources"
      :samples="samples"
      :guess="guess"
      @update:rules="update"
    />
  </div>
</template>
