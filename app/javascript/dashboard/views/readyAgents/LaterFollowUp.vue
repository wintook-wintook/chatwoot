<!--
  «Atención a prospectos» › Seguimiento › «Si deja de contestar a media plática» › Después de 24 h (2026-12-08):
  cuántos seguimientos más (0 a 3) y cada cuántos días. Lo que pasa depende del canal de cada bandeja:
    - WhatsApp: cada seguimiento con su plantilla aprobada (las que sirven para retomar, primero); sin plantillas,
      «Crear plantilla con Dali»;
    - chat de la página, Telegram, correo…: el agente le escribe con sus palabras (Motor2::FollowUpLater);
    - Facebook e Instagram: Meta no deja escribir después de 24 h, ahí termina.
  v-model = form.settings.follow_up  ({ later, template_days, templates: [una por seguimiento de WhatsApp] })
-->
<script>
import TemplateEye from './TemplateEye.vue';

const FOLLOW_NAME =
  /seguim|toque|record|retom|pendient|sigues|contacto|follow|nudge|reminder/i;
const NOT_FOLLOW = /event|contrat|encuesta|survey|cita|pago|factura|cumple/i;
const META = ['Channel::FacebookPage', 'Channel::Instagram'];
const isWhatsapp = inbox => String(inbox.channel_type).includes('Whatsapp');

export default {
  name: 'LaterFollowUp',
  components: { TemplateEye },
  model: { prop: 'value', event: 'input' },
  props: {
    value: { type: Object, required: true },
    // Plantillas aprobadas de su (primera) bandeja de WhatsApp.
    templates: { type: Array, default: () => [] },
    // Las bandejas donde atiende: { id, name, channel_type }.
    inboxes: { type: Array, default: () => [] },
  },
  emits: ['input'],
  computed: {
    later() {
      return Number(this.value.later || 0);
    },
    whatsappInbox() {
      return this.inboxes.find(isWhatsapp) || null;
    },
    freeInboxes() {
      return this.inboxes.filter(
        i => !isWhatsapp(i) && !META.includes(i.channel_type)
      );
    },
    metaInboxes() {
      return this.inboxes.filter(i => META.includes(i.channel_type));
    },
    // Las de seguimiento primero.
    sortedTemplates() {
      const follow = n => FOLLOW_NAME.test(n) && !NOT_FOLLOW.test(n);
      return [
        ...this.templates.filter(follow),
        ...this.templates.filter(n => !follow(n)),
      ];
    },
    createTemplateUrl() {
      if (!this.whatsappInbox) return '';
      return this.$router.resolve({
        name: 'whatsapp_templates_new',
        params: { accountId: this.$route.params.accountId },
        query: { inbox_id: this.whatsappInbox.id },
      }).href;
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`READY_AGENTS.LATER_FOLLOW.${key}`, params);
    },
    names(list) {
      return list.map(i => i.name).join(', ');
    },
    setLater(count) {
      const templates = (this.value.templates || []).slice(0, count);
      this.$emit('input', { ...this.value, later: count, templates });
    },
    setDays(days) {
      this.$emit('input', { ...this.value, template_days: days });
    },
    setTemplate(index, name) {
      const templates = [...(this.value.templates || [])];
      templates[index] = name;
      this.$emit('input', {
        ...this.value,
        templates: templates.slice(0, this.later).filter(Boolean),
      });
    },
  },
};
</script>

<template>
  <fieldset class="flex flex-col gap-2" data-test="later-follow-up">
    <legend class="field-label">{{ t('TITLE') }}</legend>
    <div class="flex flex-wrap items-center gap-2 text-sm">
      <select
        class="!mb-0 !w-20"
        :value="later"
        data-test="later-count"
        @change="setLater(Number($event.target.value))"
      >
        <option v-for="n in [0, 1, 2, 3]" :key="n" :value="n">{{ n }}</option>
      </select>
      {{ t('MORE') }}
      <template v-if="later">
        {{ t('EVERY') }}
        <select
          class="!mb-0 !w-20"
          :value="value.template_days || 2"
          @change="setDays(Number($event.target.value))"
        >
          <option v-for="d in [1, 2, 3, 5, 7]" :key="d" :value="d">
            {{ d }}
          </option>
        </select>
        {{ t('DAYS') }}
      </template>
    </div>

    <template v-if="later">
      <!-- WhatsApp: una plantilla por seguimiento -->
      <div
        v-if="whatsappInbox"
        class="flex flex-col gap-1 p-2 border rounded-md border-slate-100 dark:border-slate-700"
      >
        <span class="text-xs font-medium text-slate-600 dark:text-slate-300">
          {{ t('WHATSAPP', { inbox: whatsappInbox.name }) }}
        </span>
        <template v-if="templates.length">
          <label
            v-for="i in later"
            :key="i"
            class="flex flex-wrap items-center gap-2 text-sm"
          >
            {{ t('SLOT', { n: i }) }}
            <select
              class="!mb-0 flex-1 min-w-[10rem]"
              :value="(value.templates || [])[i - 1] || ''"
              @change="setTemplate(i - 1, $event.target.value)"
            >
              <option value="">{{ t('NO_TEMPLATE') }}</option>
              <option v-for="name in sortedTemplates" :key="name" :value="name">
                {{ name }}
              </option>
            </select>
            <TemplateEye
              v-if="(value.templates || [])[i - 1]"
              :key="(value.templates || [])[i - 1]"
              :name="(value.templates || [])[i - 1]"
            />
          </label>
          <p class="m-0 text-xs text-slate-500">{{ t('SLOT_HINT') }}</p>
        </template>
        <p v-else class="m-0 text-xs text-amber-700" data-test="no-templates">
          {{ t('NO_TEMPLATES') }}
          <a
            :href="createTemplateUrl"
            target="_blank"
            rel="noopener noreferrer"
            class="font-medium text-woot-600 hover:underline"
          >
            {{ t('CREATE') }}
          </a>
        </p>
      </div>
      <!-- Chat de la página, Telegram, correo: con sus palabras -->
      <p
        v-if="freeInboxes.length"
        class="p-2 m-0 text-xs rounded-md bg-slate-25 dark:bg-slate-800 text-slate-600 dark:text-slate-300"
        data-test="free-channels"
      >
        {{ t('FREE', { inboxes: names(freeInboxes) }) }}
      </p>
      <p
        v-if="metaInboxes.length"
        class="m-0 text-xs text-amber-700"
        data-test="meta-channels"
      >
        {{ t('META', { inboxes: names(metaInboxes) }) }}
      </p>
      <p v-if="!inboxes.length" class="m-0 text-xs text-slate-500">
        {{ t('NO_INBOX') }}
      </p>
    </template>
  </fieldset>
</template>
