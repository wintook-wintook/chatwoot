<!--
  Campaña con IA · Comunicar — paso «Lo que comunicas»: qué comunicas (nombre corto, llena {{oferta}}), «Pedir acuse de
  recibido», UN solo campo con la información (lo que sabe la IA para contestar, junto con las fuentes) y el flyer
  (CampaignFiles). Preguntas autorizadas y ligas quedan en «Más opciones», cerrado.
  No persigue nada: sin acuse (offer_goal 'none') solo manda y contesta; con acuse ('receipt') cuenta quién confirmó.
  Las repeticiones programadas van en «Mensajes»; a quién pasa si pide una persona, en «Cuando contesta».
  .sync: brief (offer_what, offer_goal, facts.notice, objections, links…)
-->
<script>
import CampaignKnowledge from './CampaignKnowledge.vue';

export default {
  name: 'CommunicateMessage',
  components: { CampaignKnowledge },
  props: {
    brief: { type: Object, required: true },
    kit: { type: Object, default: null },
    campaignId: { type: Number, default: null },
    save: { type: Function, required: true },
  },
  emits: ['update:brief'],
  computed: {
    receipt() {
      return this.brief.offer_goal === 'receipt';
    },
    info() {
      return (this.brief.facts || {}).notice || '';
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CAMPAIGNS2.COMMUNICATE_FLOW.MESSAGE.${key}`, params);
    },
    set(changes) {
      this.$emit('update:brief', { ...this.brief, ...changes });
    },
    setInfo(text) {
      this.set({ facts: { ...(this.brief.facts || {}), notice: text } });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <label class="block">
      <span class="field-label">{{ t('WHAT') }}</span>
      <input
        :value="brief.offer_what"
        type="text"
        maxlength="200"
        :placeholder="t('WHAT_PLACEHOLDER')"
        @input="set({ offer_what: $event.target.value })"
      />
      <span class="block text-xs text-slate-500">{{ t('WHAT_HINT') }}</span>
    </label>

    <label
      class="flex items-start gap-2 p-3 mb-0 text-sm border rounded-md cursor-pointer border-slate-100 dark:border-slate-700"
      data-test="communicate-receipt"
    >
      <input
        type="checkbox"
        class="!m-0 mt-1"
        :checked="receipt"
        @change="
          set({ offer_goal: $event.target.checked ? 'receipt' : 'none' })
        "
      />
      <span>
        <span class="font-semibold">{{ t('RECEIPT') }}</span>
        <span class="block text-xs text-slate-500">
          {{ receipt ? t('RECEIPT_ON') : t('RECEIPT_OFF') }}
        </span>
      </span>
    </label>

    <label class="block" data-test="communicate-info">
      <span class="field-label">{{ t('INFO') }}</span>
      <textarea
        :value="info"
        rows="7"
        maxlength="1500"
        class="!mb-0"
        :placeholder="t('INFO_PLACEHOLDER')"
        @input="setInfo($event.target.value)"
      />
      <span class="block text-xs text-slate-500">
        {{ t('INFO_HINT', { n: info.length }) }}
      </span>
    </label>

    <CampaignKnowledge
      :brief="brief"
      kind="communicate"
      :kit="kit"
      :campaign-id="campaignId"
      :save="save"
      :hidden-facts="['notice']"
      extras-folded
      @update:brief="$emit('update:brief', $event)"
    />
  </div>
</template>
