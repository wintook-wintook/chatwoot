<!--
  Campaña con IA — pestaña «Cómo platica», la misma para todos los tipos (2026-12-14):
    siempre  si no encuentra la respuesta · si pide una persona, a quién · lo que contesta en cada momento
    con todos los ajustes  otro tema · esperar antes de contestar · mensaje al pasarlo a una persona · indicaciones
  Invitar no enseña las indicaciones (2026-12-14), salvo que la campaña ya las traiga escritas.
  Comunicar no lleva indicaciones (van en «La información») y sus respuestas salen solo con todos los ajustes.
  .sync: brief (not_found, off_topic, handoff_message, relay…, replies, labels) · attend (settings.reply_wait, instructions)
  · emite go(paso) para cambiar a quién se pasa en su pestaña. Backend: Motor2::Functions::CampaignTalk.
-->
<script>
import ReplyWait from 'dashboard/views/readyAgents/ReplyWait.vue';
import InboxEscalation from 'dashboard/views/readyAgents/InboxEscalation.vue';
import closingPreview, {
  closingVarsText,
} from 'dashboard/views/readyAgents/closingPreview';
import CampaignAttend from './CampaignAttend.vue';
import CampaignReplies from './CampaignReplies.vue';
import FoldSection from './FoldSection.vue';
import NotFoundRule, { talkChoices } from './NotFoundRule.vue';
import { OWN_STEP, picksPerson } from './wizardSteps';

// Los tipos que no enseñan «Indicaciones» si están vacías.
const NO_NOTES = ['invite'];

export default {
  name: 'CampaignTalk',
  components: {
    ReplyWait,
    InboxEscalation,
    CampaignAttend,
    CampaignReplies,
    FoldSection,
    NotFoundRule,
  },
  props: {
    brief: { type: Object, required: true },
    attend: { type: Object, default: null },
    kit: { type: Object, default: null },
    users: { type: Array, default: () => [] },
    teams: { type: Array, default: () => [] },
    quick: { type: Boolean, default: false },
    // Las bandejas de la campaña: si avisan y escalan cuando nadie le contesta (InboxEscalation).
    inboxIds: { type: Array, default: () => [] },
  },
  emits: ['update:brief', 'update:attend', 'go'],
  data() {
    const { instructions } = (this.attend && this.attend.settings) || {};
    // Se decide al abrir la pestaña: si las borra, el campo no desaparece mientras escribe.
    return { hadNotes: !!(instructions || '').trim() };
  },
  computed: {
    showNotes() {
      if (!this.attend || this.isCommunicate) return false;
      return this.hadNotes || !NO_NOTES.includes(this.kind);
    },
    kind() {
      return this.brief.kind;
    },
    isCommunicate() {
      return this.kind === 'communicate';
    },
    hasUnknown() {
      return talkChoices('not_found', this.kind).length > 0;
    },
    // Si la campaña ya pasa a los interesados a una persona, es la misma; si van al agente de la bandeja, o no hay a
    // quién pasarlos (cita, compra en línea, ya pagó…), se elige aquí.
    choosesHere() {
      return (
        this.brief.relay !== 'person' ||
        picksPerson(this.kind, this.brief.offer_goal)
      );
    },
    personTitle() {
      const passes = this.isCommunicate && this.brief.not_found !== 'silent';
      return this.t(passes ? 'PERSON_UNKNOWN' : 'PERSON');
    },
    settings() {
      return (this.attend && this.attend.settings) || {};
    },
    closingVars() {
      return { vars: closingVarsText(['contacto', 'asesor', 'cuando']) };
    },
    closingSample() {
      return closingPreview(this.brief.handoff_message, {
        agent: (this.attend && this.attend.display_name) || '',
      });
    },
    ownStep() {
      return OWN_STEP[this.kind];
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`CAMPAIGNS2.TALK.${key}`, params);
    },
    agents(key) {
      return this.$t(`READY_AGENTS.${key}`);
    },
    set(changes) {
      this.$emit('update:brief', { ...this.brief, ...changes });
    },
    setWait(seconds) {
      this.$emit('update:attend', {
        ...this.attend,
        settings: { ...this.settings, reply_wait: seconds },
      });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <NotFoundRule
      v-if="hasUnknown"
      :kind="kind"
      :value="brief.not_found"
      @input="set({ not_found: $event })"
    />

    <!-- Si pide hablar con una persona -->
    <section
      class="flex flex-col gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-700"
      data-test="talk-person"
    >
      <p class="m-0 text-sm font-semibold">{{ personTitle }}</p>
      <p v-if="!choosesHere" class="m-0 text-xs text-slate-500">
        {{ t(`PERSON_SAME.${ownStep}`) }}
        <button
          type="button"
          class="text-woot-600 hover:underline"
          data-view-ok
          @click="$emit('go', ownStep)"
        >
          {{ t('PERSON_CHANGE') }}
        </button>
      </p>
      <div
        v-else
        class="grid grid-cols-1 gap-2 sm:grid-cols-2"
        data-test="person-picker"
      >
        <label class="block mb-0">
          <span class="field-label">{{ agents('FIELDS.HANDOFF_USER') }}</span>
          <select
            class="!mb-0"
            :value="brief.relay_user_id"
            @change="set({ relay_user_id: $event.target.value })"
          >
            <option value="">{{ agents('FIELDS.NOBODY') }}</option>
            <option v-for="u in users" :key="u.id" :value="u.id">
              {{ u.name }}
            </option>
          </select>
        </label>
        <label class="block mb-0">
          <span class="field-label">{{ agents('FIELDS.HANDOFF_TEAM') }}</span>
          <select
            class="!mb-0"
            :value="brief.relay_team_id"
            @change="set({ relay_team_id: $event.target.value })"
          >
            <option value="">{{ agents('FIELDS.NO_TEAM') }}</option>
            <option v-for="team in teams" :key="team.id" :value="team.id">
              {{ team.name }}
            </option>
          </select>
        </label>
      </div>
      <!-- El mensaje final, tal cual (lo manda el sistema, no la IA) -->
      <label v-if="!quick" class="block mb-0" data-test="handoff-message">
        <span class="field-label">{{ t('HANDOFF_MESSAGE') }}</span>
        <textarea
          :value="brief.handoff_message"
          rows="2"
          maxlength="500"
          class="!mb-0"
          :placeholder="agents('AT_QUALIFY.EMPTY_PLACEHOLDER')"
          @input="set({ handoff_message: $event.target.value })"
        />
        <span class="block text-xs text-slate-500">
          {{ t('HANDOFF_HINT', closingVars) }}
        </span>
        <span
          v-if="closingSample"
          class="block mt-1 text-xs text-slate-600 dark:text-slate-300"
        >
          {{ $t('READY_AGENTS.TALK.WELCOME_PREVIEW', { text: closingSample }) }}
        </span>
      </label>
    </section>
    <!-- Si nadie le contesta después de pasarlo: lo decide la bandeja (2026-12-15) -->
    <InboxEscalation :inbox-ids="inboxIds" />

    <template v-if="!quick">
      <NotFoundRule
        rule="off_topic"
        :kind="kind"
        :value="brief.off_topic"
        @input="set({ off_topic: $event })"
      />
      <section
        v-if="attend"
        class="p-3 border rounded-md border-slate-100 dark:border-slate-700"
      >
        <ReplyWait :value="settings.reply_wait" @input="setWait" />
      </section>
      <CampaignAttend
        v-if="showNotes"
        section="notes"
        :value="attend"
        :notes-example="t(`NOTES_EXAMPLE.${kind}`)"
        @input="$emit('update:attend', $event)"
      />
    </template>

    <FoldSection
      v-if="!isCommunicate || !quick"
      :title="t(isCommunicate ? 'TEXTS_COMMUNICATE' : 'TEXTS')"
      :about="t(`TEXTS_ABOUT.${kind}`)"
    >
      <CampaignReplies
        :brief="brief"
        :kind="kind"
        :kit="kit"
        compact
        @update:brief="$emit('update:brief', $event)"
      />
    </FoldSection>
  </div>
</template>
