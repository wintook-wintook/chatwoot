<!--
  Campaña con IA · Invitar — en «Mensajes»: los recordatorios del evento (TrackingCampaigns::EventReminders):
  un día antes y una hora antes. Cada uno se prende o apaga y elige a quién: «Solo a los que confirmaron» o
  «Confirmados y los que no han contestado» (a estos les llega una última invitación, con su propio texto). De
  fábrica: un día antes a los dos grupos; una hora antes, solo a los confirmados. Nunca a los que dijeron que no.
  En WhatsApp, a quien no escribió en 24 h solo le llega con plantilla (una para confirmados y otra, opcional, para
  los que no han contestado).
  .sync: brief (reminders { day_before, hour_before, day_who, hour_who, day_text, day_pending_text, hour_text,
  hour_pending_text, template, pending_template })
-->
<script>
import MessageChoice from './MessageChoice.vue';
import TemplateEye from '../readyAgents/TemplateEye.vue';
import TemplateVarRows from './TemplateVarRows.vue';
import { sampleValues } from './campaignFlow';

// Lo que se puede poner en cada variable de la plantilla de los avisos (EventReminderSettings::VAR_SOURCES).
const VAR_SOURCES = [
  'contact_first_name',
  'contact_name',
  'contact_company',
  'event_name',
  'event_date',
  'event_place',
  'event_link',
  'ai',
  'text',
];

const DEFAULTS = {
  day_before:
    '¡Hola {{nombre}}! 😊 Te recordamos que mañana es {{evento}}: {{cuando}}. {{lugar}} ¡Te esperamos!',
  hour_before:
    '¡Hola {{nombre}}! En una hora empieza {{evento}}. {{liga}} ¡Nos vemos!',
  day_before_pending:
    '¡Hola {{nombre}}! Mañana es {{evento}}: {{cuando}}. ¿Te apartamos tu lugar? {{liga}}',
  hour_before_pending:
    '¡Hola {{nombre}}! En una hora empieza {{evento}}. ¿Te animas? {{liga}}',
};
const PREFIX = { day_before: 'day', hour_before: 'hour' };
const DEFAULT_WHO = { day_before: 'pending', hour_before: 'confirmed' };

export default {
  name: 'EventReminders',
  components: { MessageChoice, TemplateEye, TemplateVarRows },
  props: {
    brief: { type: Object, required: true },
    // «Redactar con Dali» en el mensaje fijo: la campaña y cómo guardarla antes.
    campaignId: { type: Number, default: null },
    save: { type: Function, default: null },
    isWhatsapp: { type: Boolean, default: false },
    templates: { type: Array, default: () => [] },
    // Las plantillas con su texto ({ name, body }), para elegir de dónde sale cada variable.
    templateObjects: { type: Array, default: () => [] },
    event: { type: Object, default: null },
  },
  emits: ['update:brief'],
  data() {
    return {
      kinds: ['day_before', 'hour_before'],
      whoOptions: ['confirmed', 'pending'],
      varSources: VAR_SOURCES,
    };
  },
  computed: {
    reminders() {
      return {
        day_before: true,
        hour_before: true,
        day_who: DEFAULT_WHO.day_before,
        hour_who: DEFAULT_WHO.hour_before,
        template: '',
        pending_template: '',
        ...(this.brief.reminders || {}),
      };
    },
    samples() {
      return {
        ...sampleValues(this.brief, this.event),
        event_link: (this.event && this.event.meeting_url) || 'https://…',
      };
    },
    // Las plantillas elegidas (sin repetir), con su texto.
    chosenTemplates() {
      const names = [this.reminders.template];
      if (this.anyPending) names.push(this.reminders.pending_template);
      return [...new Set(names.filter(Boolean))]
        .map(name => this.templateObjects.find(tpl => tpl.name === name))
        .filter(Boolean);
    },
    anyPending() {
      return this.kinds.some(
        kind => this.reminders[kind] && this.who(kind) === 'pending'
      );
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CAMPAIGNS2.REMINDERS.${key}`, params);
    },
    set(field, value) {
      this.$emit('update:brief', {
        ...this.brief,
        reminders: { ...this.reminders, [field]: value },
      });
    },
    prefix(kind) {
      return PREFIX[kind];
    },
    who(kind) {
      return this.reminders[`${PREFIX[kind]}_who`] || DEFAULT_WHO[kind];
    },
    textKey(kind, pending) {
      return `${PREFIX[kind]}_${pending ? 'pending_text' : 'text'}`;
    },
    // ¿Lo escribe la IA al momento? (de fábrica, sí)
    aiOn(kind, pending) {
      return this.reminders[this.aiKey(kind, pending)] !== false;
    },
    aiKey(kind, pending) {
      return `${PREFIX[kind]}_${pending ? 'pending_ai' : 'ai'}`;
    },
    rulesOf(name) {
      return (this.reminders.template_vars || {})[name] || {};
    },
    setRules(name, rules) {
      this.set('template_vars', {
        ...(this.reminders.template_vars || {}),
        [name]: rules,
      });
    },
    // Sin regla: {{1}} o {{nombre}} es el nombre del contacto; las demás, la IA con el texto del aviso (como antes).
    guessVar(variable, index) {
      const key = String(variable).toLowerCase();
      if (index === 0 || ['nombre', 'name'].includes(key))
        return 'contact_first_name';
      if (['evento', 'event'].includes(key)) return 'event_name';
      if (['cuando', 'fecha', 'date'].includes(key)) return 'event_date';
      if (['lugar', 'place'].includes(key)) return 'event_place';
      if (['liga', 'link', 'url'].includes(key)) return 'event_link';
      return 'ai';
    },
    placeholder(kind, pending) {
      return DEFAULTS[pending ? `${kind}_pending` : kind];
    },
  },
};
</script>

<template>
  <section
    class="flex flex-col gap-3 p-3 border rounded-md border-slate-100 dark:border-slate-700"
  >
    <div>
      <p class="m-0 text-sm font-semibold">{{ t('TITLE') }}</p>
      <p class="m-0 text-xs text-slate-500">{{ t('HINT') }}</p>
    </div>
    <div
      v-for="kind in kinds"
      :key="kind"
      class="flex flex-col gap-1 pb-2 border-b border-slate-50 dark:border-slate-800 last:border-b-0"
    >
      <div class="flex flex-wrap items-center gap-2">
        <label class="flex items-center gap-2 mb-0 text-sm font-medium">
          <input
            :checked="reminders[kind]"
            type="checkbox"
            class="!m-0"
            @change="set(kind, $event.target.checked)"
          />
          {{ t(`KINDS.${kind}`) }}
        </label>
        <select
          v-if="reminders[kind]"
          :value="who(kind)"
          class="!mb-0 !w-auto !h-8 !py-0 text-sm"
          @change="set(`${prefix(kind)}_who`, $event.target.value)"
        >
          <option v-for="option in whoOptions" :key="option" :value="option">
            {{ t(`WHO.${option}`) }}
          </option>
        </select>
      </div>
      <template v-if="reminders[kind]">
        <template
          v-for="pending in who(kind) === 'pending' ? [false, true] : [false]"
        >
          <span :key="`l${pending}`" class="text-xs font-medium text-slate-600">
            {{ pending ? t('TO_PENDING') : t('TO_CONFIRMED') }}
          </span>
          <MessageChoice
            :key="`m${pending}`"
            :value="reminders[textKey(kind, pending)] || ''"
            :ai="aiOn(kind, pending)"
            :placeholder="placeholder(kind, pending)"
            :ai-hint="pending ? t('AI_HINT_PENDING') : t('AI_HINT_CONFIRMED')"
            :fixed-hint="t('FIXED_HINT')"
            :maxlength="600"
            :dali="{ target: 'reminder', extra: { kind, pending } }"
            :campaign-id="campaignId"
            :save="save"
            @update:value="set(textKey(kind, pending), $event)"
            @update:ai="set(aiKey(kind, pending), $event)"
          />
        </template>
      </template>
    </div>
    <p class="m-0 text-[11px] text-slate-500">{{ t('NEVER') }}</p>
    <p class="m-0 text-[11px] text-slate-500">{{ t('VARIABLES') }}</p>
    <div v-if="isWhatsapp" class="grid grid-cols-1 gap-2 sm:grid-cols-2">
      <label class="block">
        <span class="field-label">{{ t('TEMPLATE') }}</span>
        <span class="flex items-center gap-2">
          <select
            :value="reminders.template"
            class="!mb-0"
            @change="set('template', $event.target.value)"
          >
            <option value="">{{ t('NO_TEMPLATE') }}</option>
            <option v-for="name in templates" :key="name" :value="name">
              {{ name }}
            </option>
          </select>
          <TemplateEye
            v-if="reminders.template"
            :key="reminders.template"
            :name="reminders.template"
          />
        </span>
      </label>
      <label v-if="anyPending" class="block">
        <span class="field-label">{{ t('PENDING_TEMPLATE') }}</span>
        <span class="flex items-center gap-2">
          <select
            :value="reminders.pending_template"
            class="!mb-0"
            @change="set('pending_template', $event.target.value)"
          >
            <option value="">{{ t('SAME_TEMPLATE') }}</option>
            <option v-for="name in templates" :key="name" :value="name">
              {{ name }}
            </option>
          </select>
          <TemplateEye
            v-if="reminders.pending_template"
            :key="reminders.pending_template"
            :name="reminders.pending_template"
          />
        </span>
      </label>
      <span class="text-xs text-slate-500 sm:col-span-2">
        {{ t('TEMPLATE_HINT') }}
        <template v-if="anyPending">{{ t('COST_HINT') }}</template>
      </span>
      <div
        v-for="tpl in chosenTemplates"
        :key="tpl.name"
        class="flex flex-col gap-1 sm:col-span-2"
      >
        <span class="text-xs font-medium text-slate-600">
          {{ t('TEMPLATE_VARS', { name: tpl.name }) }}
        </span>
        <TemplateVarRows
          :template="tpl"
          :rules="rulesOf(tpl.name)"
          :sources="varSources"
          :samples="samples"
          :guess="guessVar"
          @update:rules="setRules(tpl.name, $event)"
        />
      </div>
    </div>
  </section>
</template>
