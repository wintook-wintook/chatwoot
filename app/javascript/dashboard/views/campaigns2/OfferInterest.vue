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
  Conseguir prospectos (appointments, antes Generar citas; 2026-12-17): arriba, sus preguntas y la oportunidad (LeadOptions.vue).
  De las metas, una sola casilla, «Agendarle una cita» (marcada de inicio); sin marcarla, lo pasa a una persona.
  2026-12-15: en Vender productos son casillas, como «Al calificar» de Agentes listos (antes radios dentro de radios):
  cotización (se junta con lo demás) · cita o liga para comprar (una u otra) · sin cita ni liga, lo pasa a una persona.
  2026-12-15: Conseguir prospectos por correo — «Botones del correo» (EmailChoices.vue): agendar / dudas / no.
  .sync: brief (offer_goal, goal_keyword, links, relay, relay_user_id, relay_team_id, email_choices, lead) · attend (settings)
-->
<script>
import QuoteMode from 'dashboard/views/readyAgents/QuoteMode.vue';
import InboxEscalation from 'dashboard/views/readyAgents/InboxEscalation.vue';
import AppointmentTypePicker from 'dashboard/views/readyAgents/AppointmentTypePicker.vue';
import RelayPicker from './RelayPicker.vue';
import EmailChoices from './EmailChoices.vue';
import LeadOptions from './LeadOptions.vue';

// Vender productos: las casillas (la cotización va aparte de la meta; la cita y la liga, una u otra).
const CHECKS = ['quote', 'appointment', 'external'];

export default {
  name: 'OfferInterest',
  components: {
    QuoteMode,
    InboxEscalation,
    RelayPicker,
    AppointmentTypePicker,
    EmailChoices,
    LeadOptions,
  },
  props: {
    brief: { type: Object, required: true },
    attend: { type: Object, default: null },
    kit: { type: Object, default: null },
    users: { type: Array, default: () => [] },
    teams: { type: Array, default: () => [] },
    calendarUsers: { type: Array, default: () => [] },
    sources: { type: Array, default: () => [] },
    templates: { type: Array, default: () => [] },
    // La bandeja de la campaña: si avisa y escala cuando nadie le contesta (InboxEscalation).
    inboxIds: { type: Array, default: () => [] },
    quick: { type: Boolean, default: false },
    isEmail: { type: Boolean, default: false },
    // Los productos de la oferta (del Catálogo o de un flyer, «No catalogado»): { id: item }.
    offerItems: { type: Object, default: () => ({}) },
    // Conseguir prospectos: los tipos de oportunidad de venta de la cuenta.
    opportunityTypes: { type: Array, default: () => [] },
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
    // Preguntas al interesado y crear la oportunidad: Conseguir prospectos y, desde 2026-12-18, Ofrecer y Vender
    // productos (apagadas hasta que las prendes).
    leadKind() {
      return ['appointments', 'offer'].includes(this.brief.kind);
    },
    // Conseguir prospectos: una sola casilla (sin cotización ni liga).
    checks() {
      return this.appointments ? ['appointment'] : CHECKS;
    },
    relayAlways() {
      return this.appointments
        ? this.$t('CAMPAIGNS2.APPT_FLOW.INTEREST.RELAY_ALWAYS')
        : this.t('RELAY_ALWAYS');
    },
    quoteOn() {
      return ['draft', 'send'].includes(this.quote.mode);
    },
    goal() {
      const goal = this.brief.offer_goal;
      return ['appointment', 'external'].includes(goal) ? goal : 'relay';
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
    // Conseguir prospectos por correo: los botones agendar / dudas / no (EmailChoices.vue).
    emailChoicesOn() {
      return this.appointments && this.isEmail;
    },
    chosenType() {
      return (
        this.appointmentTypes.find(
          x => String(x.id) === String(this.appointmentType)
        ) || null
      );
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
      const base =
        this.choice === 'appointment' && this.appointmentType
          ? this.t(
              `SUMMARY_TYPE.${this.settings.appointment_offer || 'slots'}`,
              params
            )
          : this.t(`SUMMARY.${this.choice}`, params);
      // Cotización junto con la cita o la liga; con cita, quién sigue la conversación.
      const withQuote =
        this.quoteOn && this.goal !== 'relay' && !this.appointments
          ? `${this.t('SUMMARY_QUOTE_ALSO', params)} ${base}`
          : base;
      const closing =
        this.goal === 'appointment'
          ? `${withQuote} ${this.t('AFTER_BOOKING.SUMMARY', {
              who: this.afterBookingWho,
            })}`
          : withQuote;
      const [ask, opportunity] = this.leadSummary;
      return [ask, closing, opportunity].filter(Boolean).join(' ');
    },
    // Conseguir prospectos, Ofrecer y Vender productos: cuántas preguntas le hace antes y si crea la oportunidad.
    leadSummary() {
      const lead = (this.leadKind && this.brief.lead) || {};
      const n = (lead.questions || []).filter(q => (q || '').trim()).length;
      const seller = this.users.find(
        u => String(u.id) === String(lead.user_id)
      );
      const t = (key, params) =>
        this.$t(`CAMPAIGNS2.APPT_FLOW.LEAD.${key}`, params);
      return [
        lead.ask && n
          ? t(n === 1 ? 'SUMMARY_ASK_ONE' : 'SUMMARY_ASK', { n })
          : '',
        lead.opportunity && this.opportunityTypes.length
          ? t(seller ? 'SUMMARY_OPPORTUNITY_FOR' : 'SUMMARY_OPPORTUNITY', {
              name: (seller || {}).name,
            })
          : '',
      ];
    },
    // Después de agendar: quien atiende la cita (de inicio) o una persona o equipo.
    afterBooking() {
      return this.brief.after_booking || { to: 'host' };
    },
    afterBookingWho() {
      if (this.afterBooking.to !== 'person') return this.calendarNames;
      const user = this.users.find(
        u => String(u.id) === String(this.afterBooking.user_id)
      );
      const team = this.teams.find(
        x => String(x.id) === String(this.afterBooking.team_id)
      );
      return (user || team || {}).name || this.t('WHO.nobody');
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
    checked(c) {
      return c === 'quote' ? this.quoteOn : this.goal === c;
    },
    checkDisabled(c) {
      return c === 'quote' && !this.hasOffer && !this.quoteOn;
    },
    // Casillas: la cotización se prende o apaga sola; la cita y la liga son la meta (una u otra; sin ninguna, lo pasa).
    toggle(c) {
      this.$emit('picked');
      if (c === 'quote') {
        const mode = this.quoteOn ? 'off' : 'draft';
        this.setSetting('quote', { ...this.quote, mode });
        return;
      }
      const goal = this.goal === c ? 'relay' : c;
      this.setBrief({
        offer_goal: goal,
        relay: this.brief.relay || 'agent',
        links: this.linksFor(goal),
      });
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
    // Conseguir prospectos tiene su propia explicación de cada opción.
    about(choice) {
      return this.appointments
        ? this.$t(`CAMPAIGNS2.APPT_FLOW.INTEREST.ABOUT.${choice}`)
        : this.t(`ABOUT.${choice}`);
    },
    setAfterBooking(changes) {
      const next = { ...this.afterBooking, ...changes };
      if (next.to === 'host') {
        delete next.user_id;
        delete next.team_id;
      }
      this.setBrief({ after_booking: next });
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
    <LeadOptions
      v-if="leadKind"
      :value="brief.lead"
      :types="opportunityTypes"
      :users="users"
      @input="setBrief({ lead: $event })"
    />
    <!-- Casillas (Vender productos y Conseguir prospectos) -->
    <section
      v-for="c in checks"
      :key="`check-${c}`"
      class="flex flex-col gap-2 p-3 border rounded-md"
      :class="
        checked(c)
          ? 'border-woot-400 bg-woot-25/40 dark:bg-woot-900/10'
          : 'border-slate-100 dark:border-slate-700'
      "
    >
      <label
        class="flex items-start gap-2 mb-0 text-sm"
        :class="
          checkDisabled(c) ? 'opacity-60 cursor-not-allowed' : 'cursor-pointer'
        "
      >
        <input
          type="checkbox"
          class="!m-0 mt-1"
          :checked="checked(c)"
          :disabled="checkDisabled(c)"
          :data-test="`interest-${c}`"
          @change="toggle(c)"
        />
        <span>
          <span class="font-semibold">{{ t(`CHOICES.${c}`) }}</span>
          <span class="block text-xs text-slate-500">{{ about(c) }}</span>
          <span
            v-if="c === 'quote' && !hasOffer"
            class="block text-xs text-amber-700"
            data-test="quote-needs-offer"
          >
            {{ t('QUOTE_NEEDS_OFFER') }}
          </span>
        </span>
      </label>
      <template v-if="checked(c)">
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
        <AppointmentTypePicker
          v-if="c === 'appointment' && withTypes"
          :value="appointmentType"
          :offer="settings.appointment_offer || 'slots'"
          data-test="campaign-appointment-type"
          @input="setSetting('appointment_type_id', $event)"
          @update:offer="setSetting('appointment_offer', $event)"
          @types="appointmentTypes = $event"
        />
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
        <!-- Después de agendar, quién sigue la conversación (TrackingCampaigns::AfterBooking) -->
        <div
          v-if="c === 'appointment'"
          class="flex flex-col gap-1"
          data-test="after-booking"
        >
          <span class="field-label">{{ t('AFTER_BOOKING.TITLE') }}</span>
          <label
            v-for="to in ['host', 'person']"
            :key="to"
            class="flex items-start gap-2 mb-0 text-sm"
          >
            <input
              type="radio"
              class="!m-0 mt-1"
              :checked="afterBooking.to === to"
              :data-test="`after-booking-${to}`"
              @change="setAfterBooking({ to })"
            />
            {{ t(`AFTER_BOOKING.${to}`) }}
          </label>
          <div
            v-if="afterBooking.to === 'person'"
            class="grid grid-cols-1 gap-2 sm:grid-cols-2"
          >
            <select
              class="!mb-0"
              :value="afterBooking.user_id || ''"
              @change="
                setAfterBooking({ user_id: $event.target.value || null })
              "
            >
              <option value="">{{ t('AFTER_BOOKING.NO_PERSON') }}</option>
              <option v-for="u in users" :key="u.id" :value="u.id">
                {{ u.name }}
              </option>
            </select>
            <select
              class="!mb-0"
              :value="afterBooking.team_id || ''"
              @change="
                setAfterBooking({ team_id: $event.target.value || null })
              "
            >
              <option value="">{{ t('AFTER_BOOKING.NO_TEAM') }}</option>
              <option v-for="x in teams" :key="x.id" :value="x.id">
                {{ x.name }}
              </option>
            </select>
          </div>
          <span class="block text-xs text-slate-500">
            {{ t('AFTER_BOOKING.HINT') }}
          </span>
        </div>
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
    <p v-if="!appointments" class="m-0 text-xs text-slate-500">
      {{ t('ONE_GOAL') }}
    </p>
    <!-- Sin cita ni liga: a quién lo pasa (y su plazo) -->
    <section
      v-if="goal === 'relay'"
      class="flex flex-col gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-700"
      data-test="interest-relay-block"
    >
      <p class="m-0 text-xs text-slate-500">{{ relayAlways }}</p>
      <RelayPicker
        :brief="brief"
        :users="users"
        :teams="teams"
        :title="t('RELAY_TO')"
        @update:brief="$emit('update:brief', $event)"
      />
    </section>
    <!-- Conseguir prospectos por correo: los botones del correo (agendar / dudas / no) -->
    <EmailChoices
      v-if="emailChoicesOn"
      :value="brief.email_choices"
      :appointment-type="chosenType"
      :users="users"
      :teams="teams"
      @input="setBrief({ email_choices: $event })"
    />
    <!-- Si nadie le contesta después de pasarlo: lo decide la bandeja (siempre a la vista, también en modo rápido) -->
    <InboxEscalation :inbox-ids="inboxIds" />
    <p
      class="p-3 m-0 text-sm rounded-md bg-slate-50 text-slate-700 dark:bg-slate-800 dark:text-slate-200"
      data-test="interest-summary"
    >
      {{ summary }}
    </p>
  </div>
</template>
