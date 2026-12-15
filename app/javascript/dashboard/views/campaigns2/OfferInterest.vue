<!--
  Campaña con IA · Ofrecer — paso «Cuando le interesa»: el objetivo y lo que hace la IA, en un solo lugar. Una
  opción y debajo solo su configuración:
    relay        lo paso a alguien (agente de la bandeja o persona/equipo) · en cuánto tiempo le deben escribir
    quote        le armo la cotización (borrador o se la mando; con el precio de promoción) y luego lo paso
    appointment  le agendo una cita (con quién) · recordatorio de la cita
    external     compra en línea: la liga de compra y la palabra clave, juntas
  Por dentro: quote = offer_goal 'relay' + attend.settings.quote.mode draft|send.
  2026-12-15: cada opción dice cuándo conviene; sin nada en la oferta no se puede cotizar; con solo lo de un flyer, una
  campaña nueva empieza en «Pasarlo a una persona»; en modo rápido solo lo esencial; abajo, el resumen.
  Generar citas (appointments): solo «Agendarle una cita» (la de inicio) y «Pasarlo a una persona»; sin cotización ni liga.
  .sync: brief (offer_goal, goal_keyword, links, relay, relay_user_id, relay_team_id) · attend (settings)
-->
<script>
import QuoteMode from 'dashboard/views/readyAgents/QuoteMode.vue';
import AfterHandoff from 'dashboard/views/readyAgents/AfterHandoff.vue';
import AppointmentTypePicker from 'dashboard/views/readyAgents/AppointmentTypePicker.vue';
import RelayPicker from './RelayPicker.vue';

const CHOICES = ['relay', 'quote', 'appointment', 'external'];
const APPOINTMENT_CHOICES = ['appointment', 'relay'];

export default {
  name: 'OfferInterest',
  components: { QuoteMode, AfterHandoff, RelayPicker, AppointmentTypePicker },
  props: {
    brief: { type: Object, required: true },
    attend: { type: Object, default: null },
    kit: { type: Object, default: null },
    users: { type: Array, default: () => [] },
    teams: { type: Array, default: () => [] },
    calendarUsers: { type: Array, default: () => [] },
    sources: { type: Array, default: () => [] },
    templates: { type: Array, default: () => [] },
    // La bandeja de la campaña: con escalamiento, ese manda sobre el plazo para atender (AttendHours).
    inboxIds: { type: Array, default: () => [] },
    quick: { type: Boolean, default: false },
    isEmail: { type: Boolean, default: false },
    // Los productos de la oferta (del Catálogo o de un flyer, «No catalogado»): { id: item }.
    offerItems: { type: Object, default: () => ({}) },
    // Campaña nueva en la que todavía no elige aquí: con solo lo de un flyer (o nada) se empieza en «Pasarlo».
    autoPick: { type: Boolean, default: false },
  },
  emits: ['update:brief', 'update:attend', 'picked'],
  data() {
    return { appointmentTypes: [] };
  },
  computed: {
    appointments() {
      return this.brief.kind === 'appointments';
    },
    choices() {
      return this.appointments ? APPOINTMENT_CHOICES : CHOICES;
    },
    settings() {
      return (this.attend && this.attend.settings) || {};
    },
    quote() {
      return this.settings.quote || { mode: 'off' };
    },
    choice() {
      const goal = this.brief.offer_goal;
      if (goal === 'external' || goal === 'appointment') return goal;
      if (this.appointments) return 'relay';
      return ['draft', 'send'].includes(this.quote.mode) ? 'quote' : 'relay';
    },
    hasCatalog() {
      return this.sources.some(s => s.kind === 'catalog');
    },
    products() {
      return (this.brief.products || []).filter(p => p.catalog_item_id);
    },
    // Hay qué cotizar: lo elegido del Catálogo o lo de un flyer que se agregó a la oferta.
    hasOffer() {
      return this.products.length > 0;
    },
    flyerOnly() {
      return (
        this.hasOffer &&
        this.products.every(
          p =>
            (this.offerItems[p.catalog_item_id] || {}).catalog_status ===
            'uncatalogued'
        )
      );
    },
    // A quién lo pasa, en palabras.
    relayName() {
      if ((this.brief.relay || 'agent') !== 'person')
        return this.t('WHO.agent');
      const user = this.users.find(
        u => String(u.id) === String(this.brief.relay_user_id)
      );
      const team = this.teams.find(
        x => String(x.id) === String(this.brief.relay_team_id)
      );
      const name = (user || team || {}).name;
      return name ? this.t('WHO.person', { name }) : this.t('WHO.nobody');
    },
    hoursText() {
      const hours = Number(this.settings.attend_hours) || 0;
      return hours ? this.t('SUMMARY_HOURS', { hours }) : '';
    },
    appointmentTypeName() {
      const type = this.appointmentTypes.find(
        x => String(x.id) === String(this.appointmentType)
      );
      return type ? type.name : '';
    },
    calendarNames() {
      const ids = (this.settings.appointment_user_ids || []).map(String);
      const names = this.calendarUsers
        .filter(u => ids.includes(String(u.id)))
        .map(u => u.name);
      return names.join(', ') || this.t('WHO.nobody');
    },
    summary() {
      const params = {
        who: this.relayName,
        hours: this.hoursText,
        how: this.t(
          `SUMMARY_QUOTE.${this.quote.mode === 'send' ? 'send' : 'draft'}`
        ),
        names: this.calendarNames,
        type: this.appointmentTypeName,
        keyword: (
          this.brief.goal_keyword ||
          (this.kit && this.kit.keyword) ||
          ''
        ).toUpperCase(),
      };
      if (this.choice === 'appointment' && this.appointmentType)
        return this.t(
          `SUMMARY_TYPE.${this.settings.appointment_offer || 'slots'}`,
          params
        );
      return this.t(`SUMMARY.${this.choice}`, params);
    },
    // Ofrecer (2026-12-15): el tipo de cita de Agenda avanzada pone quién atiende, duración, modalidad y lugar.
    withTypes() {
      return ['offer', 'appointments'].includes(this.brief.kind);
    },
    appointmentType() {
      return this.withTypes ? this.settings.appointment_type_id || '' : '';
    },
    purchase() {
      return (this.brief.links || []).find(l => l.use === 'package') || null;
    },
  },
  created() {
    if (
      this.autoPick &&
      this.choice === 'quote' &&
      (!this.hasOffer || this.flyerOnly)
    )
      this.pick('relay', false);
  },
  methods: {
    disabled(choice) {
      return choice === 'quote' && !this.hasOffer && this.choice !== 'quote';
    },
    choose(choice) {
      this.pick(choice);
    },
    // La liga de compra va con la información solo en «Compra en línea»; en las demás, solo si la pide (al regresar, vuelve).
    linksFor(goal) {
      const name = this.t('PURCHASE_NAME');
      const [from, to] =
        goal === 'external' ? ['request', 'package'] : ['package', 'request'];
      return (this.brief.links || []).map(l =>
        l.name === name && l.use === from ? { ...l, use: to } : l
      );
    },
    t(key, params) {
      return this.$t(`CAMPAIGNS2.OFFER_FLOW.INTEREST.${key}`, params);
    },
    // Generar citas tiene su propia explicación de cada opción.
    about(choice) {
      return this.appointments
        ? this.$t(`CAMPAIGNS2.APPT_FLOW.INTEREST.ABOUT.${choice}`)
        : this.t(`ABOUT.${choice}`);
    },
    setBrief(changes) {
      this.$emit('update:brief', { ...this.brief, ...changes });
    },
    setSettings(settings) {
      this.$emit('update:attend', { ...this.attend, settings });
    },
    setSetting(key, value) {
      this.setSettings({ ...this.settings, [key]: value });
    },
    pick(choice, byHand = true) {
      if (byHand) this.$emit('picked');
      const goal = choice === 'quote' ? 'relay' : choice;
      this.setBrief({
        offer_goal: goal,
        relay: this.brief.relay || 'agent',
        links: this.linksFor(goal),
      });
      if (choice === 'quote' && !['draft', 'send'].includes(this.quote.mode)) {
        this.setSetting('quote', { ...this.quote, mode: 'draft' });
      }
      if (choice === 'relay' && this.quote.mode !== 'off') {
        this.setSetting('quote', { ...this.quote, mode: 'off' });
      }
    },
    calendarOn(id) {
      return (this.settings.appointment_user_ids || [])
        .map(String)
        .includes(String(id));
    },
    toggleCalendar(id) {
      const ids = (this.settings.appointment_user_ids || []).map(String);
      this.setSetting(
        'appointment_user_ids',
        ids.includes(String(id))
          ? ids.filter(i => i !== String(id))
          : [...ids, String(id)]
      );
    },
    setPurchase(url) {
      const links = [...(this.brief.links || [])];
      const index = links.findIndex(l => l.use === 'package');
      if (index >= 0) links[index] = { ...links[index], url };
      else
        links.unshift({ name: this.t('PURCHASE_NAME'), use: 'package', url });
      this.setBrief({ links });
    },
  },
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <section
      v-for="c in choices"
      :key="c"
      class="flex flex-col gap-2 p-3 border rounded-md"
      :class="
        choice === c
          ? 'border-woot-400 bg-woot-25/40 dark:bg-woot-900/10'
          : 'border-slate-100 dark:border-slate-700'
      "
    >
      <label
        class="flex items-start gap-2 mb-0 text-sm"
        :class="
          disabled(c) ? 'opacity-60 cursor-not-allowed' : 'cursor-pointer'
        "
      >
        <input
          type="radio"
          class="!m-0 mt-1"
          :checked="choice === c"
          :disabled="disabled(c)"
          :data-test="`interest-${c}`"
          @change="choose(c)"
        />
        <span>
          <span class="font-semibold">{{ t(`CHOICES.${c}`) }}</span>
          <span class="block text-xs text-slate-500">
            {{ about(c) }}
          </span>
          <span
            v-if="c === 'quote' && !hasOffer"
            class="block text-xs text-amber-700"
            data-test="quote-needs-offer"
          >
            {{ t('QUOTE_NEEDS_OFFER') }}
          </span>
        </span>
      </label>

      <template v-if="choice === c">
        <!-- Cotizar: borrador o mandarla (con el precio de promoción) -->
        <QuoteMode
          v-if="c === 'quote'"
          :value="quote"
          :has-catalog="hasCatalog || hasOffer"
          :templates="templates"
          :simple="quick"
          :no-template="isEmail"
          :modes="['draft', 'send']"
          :labels="{
            draft: t('QUOTE_MODES.draft'),
            send: t('QUOTE_MODES.send'),
          }"
          @input="setSetting('quote', $event)"
        />
        <p v-if="c === 'quote' && !quick" class="m-0 text-xs text-slate-500">
          {{ t('QUOTE_PROMO') }}
        </p>

        <!-- A quién lo pasa (relevo, y después de cotizar) -->
        <RelayPicker
          v-if="c === 'relay' || c === 'quote'"
          :brief="brief"
          :users="users"
          :teams="teams"
          :title="t('RELAY_TO')"
          @update:brief="$emit('update:brief', $event)"
        />

        <!-- Agendar (Ofrecer): con un tipo de cita, todo sale del tipo y no se eligen calendarios -->
        <AppointmentTypePicker
          v-if="c === 'appointment' && withTypes"
          :value="appointmentType"
          :offer="settings.appointment_offer || 'slots'"
          data-test="campaign-appointment-type"
          @input="setSetting('appointment_type_id', $event)"
          @update:offer="setSetting('appointment_offer', $event)"
          @types="appointmentTypes = $event"
        />
        <!-- Agendar: con quién -->
        <div
          v-if="c === 'appointment' && !appointmentType"
          class="flex flex-col gap-1"
        >
          <span class="field-label">{{ t('CALENDARS') }}</span>
          <p v-if="!calendarUsers.length" class="m-0 text-xs text-amber-700">
            {{ t('NO_CALENDARS') }}
          </p>
          <label
            v-for="u in calendarUsers"
            :key="u.id"
            class="flex items-center gap-2 mb-0 text-sm"
          >
            <input
              type="checkbox"
              class="!m-0"
              :checked="calendarOn(u.id)"
              @change="toggleCalendar(u.id)"
            />
            {{ u.name }}
          </label>
        </div>

        <!-- En cuánto tiempo le deben escribir y el recordatorio de la cita -->
        <AfterHandoff
          v-if="c !== 'external' && attend && !quick"
          :value="settings"
          :templates="isEmail ? [] : templates"
          :appointments="c === 'appointment'"
          :inbox-ids="inboxIds"
          @input="setSettings"
        />

        <!-- Compra en línea: la liga y la palabra clave, juntas -->
        <div
          v-if="c === 'external'"
          class="grid grid-cols-1 gap-2 sm:grid-cols-[1fr_10rem]"
        >
          <label class="block">
            <span class="field-label">{{ t('PURCHASE_URL') }}</span>
            <input
              :value="purchase ? purchase.url : ''"
              type="url"
              class="!mb-0"
              maxlength="2000"
              :placeholder="t('PURCHASE_PLACEHOLDER')"
              @input="setPurchase($event.target.value.trim())"
            />
          </label>
          <label class="block">
            <span class="field-label">{{ t('KEYWORD') }}</span>
            <input
              :value="brief.goal_keyword"
              type="text"
              maxlength="40"
              class="!mb-0 uppercase"
              :placeholder="kit ? kit.keyword : ''"
              @input="setBrief({ goal_keyword: $event.target.value })"
            />
          </label>
          <p class="m-0 text-xs text-slate-500 sm:col-span-2">
            {{ t('KEYWORD_HINT') }}
          </p>
        </div>
      </template>
    </section>
    <p
      class="p-3 m-0 text-sm rounded-md bg-slate-50 text-slate-700 dark:bg-slate-800 dark:text-slate-200"
      data-test="interest-summary"
    >
      {{ summary }}
    </p>
  </div>
</template>
