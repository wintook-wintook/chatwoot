<!--
  «Atención a prospectos» › Calificar › Al calificar: el paso al asesor (2026-12-24, para cualquier giro;
  Motor2::Functions::ProspectAdvisor). Qué más pasa a un asesor (pass_when), si sigue contestando después (after_handoff)
  y cuándo pide los datos del cliente (contact_time). Sin contestar, el agente sigue como siempre.
  v-model = form.settings. part: 'pass' (los dos primeros) o 'contact' (el último, bajo los datos que debe juntar).
-->
<script>
const CONTACT_TIMES = ['start', 'interest', 'before', 'never'];

export default {
  name: 'ProspectAdvisor',
  props: {
    value: { type: Object, required: true },
    part: { type: String, default: 'pass' },
  },
  emits: ['input'],
  data() {
    return { CONTACT_TIMES };
  },
  methods: {
    t(key) {
      return this.$t(`READY_AGENTS.ADVISOR.${key}`);
    },
    set(key, val) {
      this.$emit('input', { ...this.value, [key]: val });
    },
  },
};
</script>

<template>
  <div v-if="part === 'pass'" class="flex flex-col gap-3">
    <label class="block">
      <span class="field-label">{{ t('PASS_WHEN') }}</span>
      <textarea
        :value="value.pass_when || ''"
        rows="2"
        maxlength="1000"
        class="!mb-1"
        data-test="pass-when"
        :placeholder="t('PASS_WHEN_PLACEHOLDER')"
        @input="set('pass_when', $event.target.value)"
      />
      <span class="block text-xs text-slate-500">
        {{ t('PASS_WHEN_HINT') }}
      </span>
    </label>
    <label class="flex items-start gap-2 text-sm">
      <input
        type="checkbox"
        class="!m-0 mt-1"
        data-test="after-handoff"
        :checked="value.after_handoff === 'keep'"
        @change="set('after_handoff', $event.target.checked ? 'keep' : '')"
      />
      <span>
        {{ t('KEEP') }}
        <span class="block text-xs text-slate-500">{{ t('KEEP_HINT') }}</span>
      </span>
    </label>
    <label class="flex items-start gap-2 text-sm">
      <input
        type="checkbox"
        class="!m-0 mt-1"
        data-test="share-contact"
        :checked="value.after_handoff === 'share'"
        @change="set('after_handoff', $event.target.checked ? 'share' : '')"
      />
      <span>
        {{ t('SHARE') }}
        <span class="block text-xs text-slate-500">{{ t('SHARE_HINT') }}</span>
        <span
          v-if="
            value.after_handoff === 'share' &&
            !(value.handoff_message || '').trim()
          "
          class="block text-xs text-amber-700"
          data-test="share-missing"
          >{{ t('SHARE_MISSING') }}</span
        >
      </span>
    </label>
  </div>
  <label v-else-if="(value.required_contact || []).length" class="block">
    <span class="field-label">{{ t('CONTACT_TIME') }}</span>
    <select
      :value="value.contact_time || ''"
      class="!mb-1"
      data-test="contact-time"
      @change="set('contact_time', $event.target.value)"
    >
      <option value="">{{ t('CONTACT_TIME_default') }}</option>
      <option v-for="time in CONTACT_TIMES" :key="time" :value="time">
        {{ t(`CONTACT_TIME_${time}`) }}
      </option>
    </select>
    <span class="block text-xs text-slate-500">
      {{ t('CONTACT_TIME_HINT') }}
    </span>
  </label>
</template>
