<!--
  Agentes listos — el ojo junto al nombre de una plantilla de WhatsApp: al darle clic muestra cómo se ve en el
  teléfono (campaigns2/PhonePreview). Busca la plantilla por nombre en las bandejas de WhatsApp del store
  (inboxes/getWhatsAppTemplates); si no la encuentra, no sale el ojo. Se usa en FollowUpPlan y AfterHandoff.
-->
<script>
import PhonePreview from 'dashboard/views/campaigns2/PhonePreview.vue';

// { components: [{ type: 'BODY', text }…], name } → { header, body, footer, buttons } (lo que pinta PhonePreview).
export const previewOf = raw => {
  if (!raw) return null;
  const parts = {};
  (raw.components || []).forEach(c => {
    parts[String(c.type || '').toUpperCase()] = c;
  });
  return {
    header:
      parts.HEADER?.format === 'TEXT' || !parts.HEADER?.format
        ? parts.HEADER?.text || ''
        : `[${String(parts.HEADER.format).toLowerCase()}]`,
    body: parts.BODY?.text || '',
    footer: parts.FOOTER?.text || '',
    buttons: (parts.BUTTONS?.buttons || []).map(b => b.text),
  };
};

export default {
  name: 'TemplateEye',
  components: { PhonePreview },
  props: {
    name: { type: String, required: true },
  },
  data() {
    return { open: false };
  },
  computed: {
    template() {
      const inboxes = this.$store.getters['inboxes/getInboxes'] || [];
      const found = inboxes
        .filter(i => String(i.channel_type).includes('Whatsapp'))
        .flatMap(i => this.$store.getters['inboxes/getWhatsAppTemplates'](i.id))
        .find(t => t.name === this.name);
      return previewOf(found);
    },
  },
  methods: {
    toggle() {
      this.open = !this.open;
    },
  },
};
</script>

<template>
  <span class="relative inline-flex">
    <button
      v-if="template"
      type="button"
      class="inline-flex items-center px-1 text-slate-500 hover:text-woot-600"
      :title="$t('READY_AGENTS.TEMPLATE_EYE.SHOW')"
      :aria-label="$t('READY_AGENTS.TEMPLATE_EYE.SHOW')"
      @click.prevent.stop="toggle"
    >
      <fluent-icon icon="eye-show" size="14" />
    </button>
    <div
      v-if="template && open"
      class="absolute left-0 z-20 p-2 mt-1 bg-white border rounded-lg shadow-lg top-full w-72 dark:bg-slate-900 border-slate-100 dark:border-slate-700"
      @click.stop
    >
      <div class="flex items-center justify-between mb-1 text-xs">
        <span class="font-medium truncate">{{ name }}</span>
        <button
          type="button"
          class="text-slate-500 hover:underline"
          @click.prevent.stop="open = false"
        >
          {{ $t('READY_AGENTS.TEMPLATE_EYE.HIDE') }}
        </button>
      </div>
      <PhonePreview :template="template" />
    </div>
  </span>
</template>
