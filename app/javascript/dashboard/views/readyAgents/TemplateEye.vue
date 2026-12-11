<!--
  Agentes listos y campañas — el botón «Ver» junto a una plantilla de WhatsApp: al darle clic muestra cómo se ve en
  el teléfono (campaigns2/PhonePreview). Busca la plantilla por nombre en las bandejas de WhatsApp del store
  (inboxes/getWhatsAppTemplates; con inboxId, primero en esa). Si el store aún no tiene las bandejas, las carga; si
  aun así no la encuentra, el botón sigue y dice que no se encontró (no desaparece). Se usa en FollowUpPlan,
  AfterHandoff, QuoteMode, ReadyAgentModal, CollectionsAgentModal y en las campañas (AppointmentReminder, LastCall,
  EventReminders).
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
    inboxId: { type: [Number, String], default: null },
  },
  data() {
    return { open: false, loading: false };
  },
  computed: {
    template() {
      const inboxes = (this.$store.getters['inboxes/getInboxes'] || []).filter(
        i => String(i.channel_type).includes('Whatsapp')
      );
      const own = inboxes.filter(i => Number(i.id) === Number(this.inboxId));
      const found = [...own, ...inboxes]
        .flatMap(i => this.$store.getters['inboxes/getWhatsAppTemplates'](i.id))
        .find(t => t.name === this.name);
      return previewOf(found);
    },
  },
  methods: {
    async toggle() {
      this.open = !this.open;
      if (!this.open || this.template || this.loading) return;
      // No está en el store: se vuelven a pedir las bandejas (traen sus plantillas).
      this.loading = true;
      try {
        await this.$store.dispatch('inboxes/get');
      } catch (_e) {
        // sin red: se queda el aviso de «no se encontró»
      } finally {
        this.loading = false;
      }
    },
  },
};
</script>

<template>
  <span class="relative inline-flex">
    <button
      type="button"
      class="inline-flex items-center gap-1 px-2 py-0.5 text-xs font-medium border rounded-md shrink-0 text-woot-600 border-slate-200 hover:bg-slate-50 dark:border-slate-600 dark:hover:bg-slate-800"
      :title="$t('READY_AGENTS.TEMPLATE_EYE.SHOW')"
      @click.prevent.stop="toggle"
    >
      <fluent-icon icon="eye-show" size="12" />
      {{ $t('READY_AGENTS.TEMPLATE_EYE.BUTTON') }}
    </button>
    <div
      v-if="open"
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
      <PhonePreview v-if="template" :template="template" />
      <p v-else class="m-0 text-xs text-slate-500">
        {{
          loading
            ? $t('READY_AGENTS.TEMPLATE_EYE.LOADING')
            : $t('READY_AGENTS.TEMPLATE_EYE.NOT_FOUND')
        }}
      </p>
    </div>
  </span>
</template>
