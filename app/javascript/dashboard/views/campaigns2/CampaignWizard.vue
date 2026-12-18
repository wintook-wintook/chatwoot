<!--
  Campaña con IA (Motor 2.0) — la pantalla para crear o modificar una campaña (la 1.0, CampaignForm, no cambia). Las
  pestañas son las de los Agentes listos, las mismas para todos los tipos (wizardSteps.js, 2026-12-14): La campaña ·
  A quién · Mensajes · [la propia del tipo] · Qué sabe · Cómo platica · Imágenes y archivos · Tu empresa · Pruébalo y
  lanza. La propia: Ofrecer y Reactivar «Cuando le interesa», Invitar «Cómo confirma», Recordar «Cómo se paga»,
  Encuesta «Si califica bajo». Lo nuevo abre en modo rápido y «Ver todos los ajustes» enseña lo demás. A la derecha,
  donde sirve: cómo le llega el mensaje y el chat de prueba.
  El tipo se elige ANTES (cuadro de «Nueva campaña»: ?kind=…; si falta, CampaignKindPicker aquí) y ya no se cambia.
  Ruta: tracking-dashboard/campaigns2/new?kind=… | campaigns2/:campaignId/edit.
-->
<script>
import { aiAgentsOn } from 'dashboard/helper/aiAgentsModule';
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import Motor2CampaignsAPI from 'dashboard/api/motor2Campaigns';
import CampaignRulesAPI from 'dashboard/api/campaignRules';
import CatalogItemsAPI from 'dashboard/api/catalogItems';
import WizardTabs from 'dashboard/views/readyAgents/WizardTabs.vue';
import EmailPreview from './EmailPreview.vue';
import EmailAttachments from './EmailAttachments.vue';
import SignaturePicker from './SignaturePicker.vue';
import {
  adopt,
  aiWrites,
  isInserted,
  newImage,
  onlyImages,
  RICH_KINDS,
  weight,
  withoutImages,
} from './emailFiles';
import EmailEditor, { toMarkdown } from './EmailEditor.vue';
import DaliWriter from './DaliWriter.vue';
import AudienceList from './AudienceList.vue';
import LastCall from './LastCall.vue';
import AppointmentReminder from './AppointmentReminder.vue';
import CampaignChat from './CampaignChat.vue';
import CampaignSimulator from './CampaignSimulator.vue';
import CampaignTestRun from './CampaignTestRun.vue';
import CampaignKnowledge from './CampaignKnowledge.vue';
import CampaignCases from './CampaignCases.vue';
import CampaignAttend from './CampaignAttend.vue';
import WhatsappFlow from './WhatsappFlow.vue';
import ConversationPreview from './ConversationPreview.vue';
import InviteEvent from './InviteEvent.vue';
import EventReminders from './EventReminders.vue';
import CampaignKindPicker from './CampaignKindPicker.vue';
import OfferProducts, { offerHiddenFacts } from './OfferProducts.vue';
import OfferInterest from './OfferInterest.vue';
import AppointmentsPitch from './AppointmentsPitch.vue';
import SurveyQuestions from './SurveyQuestions.vue';
import SurveyLow from './SurveyLow.vue';
import RenewDue from './RenewDue.vue';
import RenewPay from './RenewPay.vue';
import CampaignBasics from './CampaignBasics.vue';
import CommunicateKnows from './CommunicateKnows.vue';
import CampaignCompany from './CampaignCompany.vue';
import ChannelSelect from './ChannelSelect.vue';
import CampaignFiles from './CampaignFiles.vue';
import StartDate from './StartDate.vue';
import {
  GUIDE_KEYS,
  KINDS,
  fixStepOf,
  fixTabOf,
  stepsOf,
  visibleSteps,
} from './wizardSteps';
import CampaignTalk from './CampaignTalk.vue';
import { talkChoices } from './NotFoundRule.vue';
import EmailRepeat from './EmailRepeat.vue';
import {
  REPEAT_KINDS,
  repeats as repeatsPrevious,
  sourceOf,
  subjectOf,
} from './emailRepeats';
import RepeatDate from './RepeatDate.vue';
import RepeatPlan from './RepeatPlan.vue';
import LaunchPlan from './LaunchPlan.vue';
import LaunchChecklist from './LaunchChecklist.vue';
import FollowUpPlan from 'dashboard/views/readyAgents/FollowUpPlan.vue';
import TemplateVarRows from './TemplateVarRows.vue';
import {
  fillTemplate,
  sampleValues,
  signatureOf,
  sourcesOf,
  firstSource,
} from './campaignFlow';
import readOnly from './readOnly';

// «Pruébalo y lanza»: los Casos corren solos y un solo chat; simular y la prueba real, en «Más pruebas».
const TEST_TABS = ['cases', 'chat', 'more'];
const FILTER_TYPE_CONTACT = 'contact';
// «Enviar prueba a:» debajo de cada correo: oculto por ahora (2026-12-14), se prueba en «Pruébalo y lanza». true = regresa.
const SHOW_TEST_EMAIL = false;
// «Chat de prueba» a la derecha de las pestañas: igual, oculto por ahora; queda «Chatear» en «Pruébalo y lanza».
const SHOW_SIDE_CHAT = false;
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const ATTENDEE_STATUSES = [
  'invited',
  'confirmed',
  'attended',
  'no_show',
  'cancelled',
];

const blankForm = () => ({
  name: '',
  // «Cómo atiende» (la campaña arma su agente): se llena con lo de la última campaña al abrir.
  attend: null,
  inbox_id: '',
  brief: {
    kind: 'offer',
    offer_what: '',
    offer_goal: 'relay',
    goal_keyword: '',
    // La ficha (lo que sabe la IA), sus ligas, las respuestas fijas y las etiquetas del contacto (CampaignKit).
    facts: {},
    links: [],
    replies: {},
    labels: null,
    event_id: '',
    survey_questions: ['', '', ''],
    low_score: 7,
    rest_days: 7,
    warmup: false,
    // De esta oferta (además de las generales del vendedor) y quién atiende a los de esta campaña.
    objections: [],
    // WhatsApp: la apertura si la ventana está abierta y el «Mensaje 2» (sale tal cual si pide información).
    opener: '',
    touch_texts: [], // el texto fijo de cada toque con la ventana abierta (toque 1, 2…)
    content: '',
    relay: 'agent',
    relay_user_id: '',
    relay_team_id: '',
    // Invitar: recordatorios a los que confirmaron (EventReminders).
    reminders: {},
    // Comunicar: repeticiones programadas [{ at: 'AAAA-MM-DDTHH:MM' }] (TrackingCampaigns::CommunicateRepeats).
    repeats: [],
    // «Cómo platica» (Motor2::Functions::CampaignTalk): si no sabe algo, si es otro tema y el mensaje al pasarlo.
    not_found: '',
    off_topic: 'redirect',
    handoff_message: '',
    repeat_to: 'unseen', // unseen: solo a quien no lo ha visto · all: a todos
  },
  touches: {
    attempts: 2,
    every_value: 2,
    every_unit: 'days',
    templates: [],
    template_vars: {},
    emails: [],
  },
  audience: { source: { type: 'segment' }, excluded_contact_ids: [] },
  event_status: 'invited',
  start: 'now',
  scheduled_for: '',
  ends_at: '',
  respect_working_hours: true,
  daily_cap: '',
  entry_delay_minutes: 0,
  email_subject: '',
});

const localInput = value => {
  if (!value) return '';
  const d = new Date(value);
  const pad = n => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(
    d.getHours()
  )}:${pad(d.getMinutes())}`;
};

export default {
  name: 'CampaignWizard',
  directives: { readOnly },
  components: {
    WizardTabs,
    EmailPreview,
    EmailAttachments,
    SignaturePicker,
    EmailEditor,
    DaliWriter,
    AudienceList,
    LastCall,
    AppointmentReminder,
    CampaignChat,
    CampaignSimulator,
    CampaignTestRun,
    CampaignKnowledge,
    CampaignCases,
    CampaignAttend,
    WhatsappFlow,
    ConversationPreview,
    InviteEvent,
    EventReminders,
    TemplateVarRows,
    CampaignKindPicker,
    OfferProducts,
    OfferInterest,
    AppointmentsPitch,
    SurveyQuestions,
    SurveyLow,
    RenewDue,
    RenewPay,
    CampaignBasics,
    CampaignTalk,
    CommunicateKnows,
    CampaignCompany,
    ChannelSelect,
    CampaignFiles,
    StartDate,
    EmailRepeat,
    RepeatDate,
    RepeatPlan,
    LaunchPlan,
    LaunchChecklist,
    FollowUpPlan,
  },
  data() {
    return {
      step: 'campaign',
      form: blankForm(),
      options: {
        inboxes: [],
        events: [],
        users: [],
        teams: [],
        sources: [],
        calendar_users: [],
        attend: null,
      },
      loading: true,
      saving: false,
      campaignId: null,
      preview: null,
      previewLoading: false,
      audienceKey: 0, // sube para que «A quién» (AudienceList) vuelva a contar
      checks: [],
      rechecking: false, // cambió la fecha y falta revisar: el título no enseña la de antes
      asked: '', // la fecha elegida, si por el horario sale en otra
      sends: '', // cuándo sale de verdad (Motor2DateCheck#sends); vacío: en cuanto se lance
      casesRun: null, // los Casos corridos (CampaignCases): siguen al regresar a «Revisar»
      checkError: false,
      checkErrorText: '', // la causa que dio el servidor (al guardar o al revisar)
      touchDefaultsFrom: null, // { from: 'agent' | 'campaign', name }: de dónde salieron los toques de inicio
      testTo: '', // «Enviar prueba a:» vacío = al correo de quien la arma (TrackingCampaigns::TestEmail)
      inboxRules: null, // las reglas de envío de la bandeja elegida (TrackingCampaigns::SendRules)
      legacyWhat: '', // Comunicar de antes con «Qué comunicas» distinto del nombre: lo sigue usando
      loadFailed: false, // editando, no se pudo traer la campaña: no se guarda (crearía otra)
      touchTab: 1,
      messageTab: 'touches', // sub-pestaña de «Mensajes»
      testTab: 'cases',
      moreTest: 'simulate',
      // El tipo se elige antes de entrar (?kind=…) y ya no se cambia; sin tipo, se pregunta primero.
      showKindPicker: false,
      // Ofrecer: los productos elegidos (sus datos del Catálogo) y la versión de «Imágenes y archivos» (al pegar la foto).
      offerItems: {},
      // «Cuando le interesa»: ya eligió ahí (no se le cambia sola la opción).
      interestPicked: false,
      filesVersion: 0,
      campaignFiles: [], // los de la campaña, para insertar y adjuntar en el correo (emailFiles.js)
      catalogCategories: [], // Reactivar: para acotar por categoría
      // Como los Agentes listos: lo nuevo abre en modo rápido (solo lo esencial) y «Ver todos los ajustes» enseña lo demás.
      quick: false,
      sendingTest: false,
      // Lista fría de correos (solo correo)
      listFile: null,
      listName: '',
      listDays: 30,
      listInfo: null,
      uploading: false,
    };
  },
  computed: {
    // La bandeja de la campaña (InboxEscalation: si avisa y escala cuando nadie le contesta).
    campaignInboxIds() {
      return this.form.inbox_id ? [Number(this.form.inbox_id)] : [];
    },
    ...mapGetters({
      labels: 'labels/getLabels',
      currentUser: 'getCurrentUser',
    }),
    currentUserEmail() {
      return this.currentUser?.email || '';
    },
    hasTextSignature() {
      return !!((this.form.attend || {}).email_signature || '').trim();
    },
    // La de texto solo va en una campaña de antes, que no ha escogido una del catálogo.
    textSignature() {
      return this.form.brief.signature_id
        ? ''
        : (this.form.attend || {}).email_signature || '';
    },
    signatureHtml() {
      const id = Number(this.form.brief.signature_id);
      return (this.options.signatures || []).find(s => s.id === id)?.html || '';
    },
    showSideChat() {
      return SHOW_SIDE_CHAT;
    },
    showTestEmail() {
      return SHOW_TEST_EMAIL;
    },
    // ?view=1: ver cómo quedó una campaña que ya salió (solo lectura: nada se guarda).
    viewOnly() {
      return String((this.$route.query || {}).view || '') === '1';
    },
    pageTitle() {
      if (this.viewOnly) return this.t('VIEW_TITLE');
      return this.campaignId ? this.t('EDIT_TITLE') : this.t('NEW_TITLE');
    },
    // «Así llega»: el remitente como lo arma ConversationReplyMailer (agente de «Cómo atiende» + negocio de la bandeja).
    emailFrom() {
      const inbox = this.form.inbox_id
        ? this.$store.getters['inboxes/getInbox'](this.form.inbox_id) || {}
        : {};
      const business = inbox.business_name || inbox.name || '';
      const agent = ((this.form.attend || {}).display_name || '').trim();
      const professional = inbox.sender_name_type === 'professional';
      const from =
        professional || !agent
          ? business
          : this.t('EMAIL.FROM_FRIENDLY', { agent, business });
      return { from, professional };
    },
    checkErrorMessage() {
      const base = this.t('REVIEW.CHECK_ERROR');
      return this.checkErrorText ? `${base}: ${this.checkErrorText}` : base;
    },
    touchDefaultsText() {
      const d = this.touchDefaultsFrom;
      if (!d) return '';
      const key = d.from === 'agent' ? 'AGENT' : 'CAMPAIGN';
      return this.t(`MESSAGES.TOUCHES_FROM_${key}`, { name: d.name });
    },
    testToInvalid() {
      const to = (this.testTo || '').trim();
      return !!to && !EMAIL_PATTERN.test(to);
    },
    // Encuesta, invitación y Comunicar no llevan relevo: solo a quién pasa el que pide una persona.
    relayChoices() {
      return ['survey', 'invite', 'communicate'].includes(this.kind)
        ? ['person']
        : ['agent', 'person'];
    },
    // Las plantillas aprobadas de la bandeja (para el seguimiento pasadas 24 h y el aviso de la cita).
    inboxTemplates() {
      return (this.inbox?.templates || []).map(tpl => tpl.name);
    },
    // «Si contestó y luego se calla»: sus plantillas elegidas, con su texto (para sus variables).
    silentTemplates() {
      const names = ((this.form.attend?.settings || {}).follow_up || {})
        .templates;
      return (names || [])
        .map(name => (this.inbox?.templates || []).find(t => t.name === name))
        .filter(Boolean);
    },
    silentSources() {
      return sourcesOf(this.kind);
    },
    silentSamples() {
      return sampleValues(this.previewBrief, this.event);
    },
    isInvite() {
      return this.kind === 'invite';
    },
    isOffer() {
      return this.kind === 'offer';
    },
    isReactivate() {
      return this.kind === 'reactivate';
    },
    // Conseguir prospectos (2026-12-15): Ofrecer sin Catálogo; presenta lo que hace la empresa y su gancho para la cita.
    isAppointments() {
      return this.kind === 'appointments';
    },
    // Ofrecer, Generar citas y Reactivar: «Cuando le interesa», la vigencia y el seguimiento en Mensajes.
    offerLike() {
      return this.isOffer || this.isReactivate || this.isAppointments;
    },
    // Vender productos a «Clientes que ya no compran» (antes Reactivar): la IA lo trata como cliente de antes.
    winback() {
      return this.isOffer && this.sourceType === 'inactive';
    },
    // Con productos del Catálogo (Generar citas no tiene).
    withProducts() {
      return this.isOffer || this.isReactivate;
    },
    isSurvey() {
      return this.kind === 'survey';
    },
    isRenew() {
      return this.kind === 'renew';
    },
    isCommunicate() {
      return this.kind === 'communicate';
    },
    // Las variables que se pueden poner en el correo según el tipo (las llena cada contacto: ContactFacts).
    emailVars() {
      const base = ['contacto', 'empresa'];
      if (this.isRenew) return [...base, 'que_vence', 'vence', 'monto'];
      if (this.kind === 'reactivate' || this.winback)
        return [...base, 'ultima_compra', 'oferta'];
      if (this.isSurvey || this.isInvite) return base;
      return [...base, 'oferta'];
    },
    // Recordar: los días antes de vencer en que salen sus toques.
    renewOffsets() {
      return ((this.form.brief.renew_source || {}).offsets || [7, 1, 0]).map(
        Number
      );
    },
    // Qué hay en las respuestas predefinidas (Comunicar consulta solo esas).
    cannedAbout() {
      const found = (this.options.sources || []).find(
        x => x.key === 'canned_response'
      );
      return found ? found.about || '' : '';
    },
    quickText() {
      return this.$t(`READY_AGENTS.QUICK.${this.quick ? 'ON' : 'OFF'}`);
    },
    // Persigue algo: su ficha completa en «Qué sabe».
    hasGoal() {
      return !this.isCommunicate;
    },
    // Sin fecha de fin: cuándo termina sola.
    endsNote() {
      if (this.form.ends_at) return '';
      if (this.isInvite && this.event) return this.t('INVITE.ENDS_AT_EVENT');
      if (this.isRenew) return this.t('RENEW_FLOW.STAYS_ON');
      return this.offerLike && this.form.brief.valid_until
        ? this.t('OFFER_FLOW.ENDS_AT_VALIDITY')
        : '';
    },
    hiddenFacts() {
      // Invitar: cuándo y dónde salen del evento.
      if (this.isInvite) return ['when', 'place'];
      // Recordar: qué le vence sale de su contrato.
      if (this.isRenew) return ['what_due'];
      if (this.isSurvey) return [];
      // Conseguir prospectos: el gancho va en «La campaña».
      if (this.isAppointments) return ['hook'];
      return offerHiddenFacts(this.kind, this.form.brief.products);
    },
    // Lo que cambia cuándo sale: al tocarlo en «Cuándo y lanzar» se vuelve a revisar.
    launchKey() {
      const f = this.form;
      return JSON.stringify([
        f.start,
        f.scheduled_for,
        f.ends_at,
        f.respect_working_hours,
        f.daily_cap,
        f.entry_delay_minutes,
        f.brief.warmup,
      ]);
    },
    guideKey() {
      return GUIDE_KEYS[this.kind];
    },
    steps() {
      return visibleSteps(this.kind, {
        quick: this.quick,
        isEmail: this.isEmail,
      });
    },
    // Las audiencias de cada tipo (Reactivar: primero «no compran desde N días»).
    audienceTypes() {
      const base = ['segment', 'label', 'event', 'continuous'];
      const list = this.isWhatsapp ? [] : ['list'];
      if (this.isReactivate) return ['inactive', 'segment', 'label', ...list];
      // Vender productos: también a los clientes que ya no compran.
      if (this.isOffer)
        return ['segment', 'label', 'inactive', 'event', 'continuous', ...list];
      if (this.isSurvey) return ['served', ...base, ...list];
      if (this.isRenew) return ['contracts'];
      return [...base, ...list];
    },
    // Reactivar y Recordar: en la muestra sale lo último que compró o lo que le vence.
    previewFacts() {
      return this.isReactivate || this.winback || this.kind === 'renew';
    },
    testTabs() {
      return TEST_TABS;
    },
    // «Así le llega» y probar, donde sirven.
    showSide() {
      return ['messages', 'knows', 'talk', 'review'].includes(this.step);
    },
    // Audiencia «asistentes de un evento»: su propio evento (puede ser otro, p. ej. la expo pasada).
    audienceEventId() {
      return this.form.audience.source.event_id || this.form.brief.event_id;
    },
    attendeeStatuses() {
      return ATTENDEE_STATUSES;
    },
    stepLabels() {
      return Object.fromEntries(
        this.steps.map(s => [s, this.t(`${this.guideKey}.STEPS.${s}`)])
      );
    },
    stepHint() {
      return this.t(`${this.guideKey}.HINTS.${this.step}`);
    },
    segments() {
      return this.$store.getters['customViews/getCustomViewsByFilterType'](
        FILTER_TYPE_CONTACT
      );
    },
    // Lo que trae esta campaña, en una línea (TrackingCampaigns::SendRules#summary en la revisión).
    sendRulesText() {
      const f = this.form;
      const days = Number(f.brief.rest_days) || 0;
      const parts = [
        days
          ? this.t(
              f.brief.rest_all_channels
                ? 'SEND_RULES.REST_ALL'
                : 'SEND_RULES.REST_CHANNEL',
              { days }
            )
          : this.t('SEND_RULES.NO_REST'),
        this.t(
          f.respect_working_hours
            ? 'SEND_RULES.HOURS_ON'
            : 'SEND_RULES.HOURS_OFF'
        ),
        f.daily_cap
          ? this.t('SEND_RULES.CAP', { n: f.daily_cap })
          : this.t('SEND_RULES.NO_CAP'),
      ];
      if (f.brief.warmup) parts.push(this.t('SEND_RULES.WARMUP'));
      return parts.join(' · ');
    },
    inbox() {
      return this.options.inboxes.find(
        i => i.id === Number(this.form.inbox_id)
      );
    },
    isWhatsapp() {
      return /whatsapp/i.test(this.inbox?.channel_type || '');
    },
    // Cambió de canal (al duplicar o al elegir otra bandeja): lo del otro canal queda guardado y falta lo de este.
    channelSwitchKey() {
      const touches = this.form.touches || {};
      const hasTemplates = (touches.templates || []).some(Boolean);
      const hasEmails =
        !!this.form.email_subject ||
        (touches.emails || []).some(
          e => e && (e.body || (e.blocks || []).length)
        );
      if (this.isEmail && hasTemplates && !this.form.email_subject)
        return 'TO_EMAIL';
      if (this.isWhatsapp && hasEmails && !hasTemplates) return 'TO_WHATSAPP';
      return '';
    },
    isEmail() {
      return this.inbox?.channel_type === 'Channel::Email';
    },
    emailInboxes() {
      return this.options.inboxes.filter(
        i => i.channel_type === 'Channel::Email'
      );
    },
    isList() {
      return this.sourceType === 'list';
    },
    kind() {
      return this.form.brief.kind;
    },
    // Lo de fábrica del tipo (TrackingCampaigns::CampaignKit): objetivos, campos de la ficha, respuestas, etiquetas.
    kit() {
      return (this.options.kit || {})[this.kind] || null;
    },
    goals() {
      return this.kit ? this.kit.goals : ['relay'];
    },
    event() {
      return this.audienceEvents.find(
        e => e.id === Number(this.form.brief.event_id)
      );
    },
    attempts() {
      return Number(this.form.touches.attempts) || 1;
    },
    // Toques después de la apertura (por dentro, attempts = apertura + toques).
    followUps: {
      get() {
        return Math.max(0, this.attempts - 1);
      },
      set(n) {
        this.form.touches.attempts = Number(n) + 1;
      },
    },
    // Sub-pestañas de «Mensajes»: la información completa (WhatsApp) y lo de cada tipo, aparte.
    messageTabs() {
      const tabs = [this.isEmail ? 'emails' : 'touches'];
      // Comunicar: solo el mensaje y sus repeticiones (sin «Información completa» ni «Si contesta y luego se calla»).
      if (this.isCommunicate) return tabs;
      if (this.isWhatsapp) tabs.push('info');
      if (this.isInvite) tabs.push('reminders');
      // Ofrecer y Reactivar con vigencia: el «Último aviso» antes de que termine (TrackingCampaigns::LastCall).
      if (this.offerLike && this.form.brief.valid_until) tabs.push('last_call');
      // Con objetivo «cita»: el recordatorio de la cita (TrackingCampaigns::AppointmentReminder).
      if (this.offerLike && this.form.brief.offer_goal === 'appointment') {
        tabs.push('appointment');
      }
      // Quien ya platicó y dejó de contestar: en todos los tipos (el vendedor lo vuelve a buscar).
      // En modo rápido se queda con lo recomendado.
      if (this.form.attend && !this.quick) tabs.push('silent');
      return tabs;
    },
    currentMessageTab() {
      return this.messageTabs.includes(this.messageTab)
        ? this.messageTab
        : this.messageTabs[0];
    },
    touchNumbers() {
      return Array.from({ length: this.attempts }, (_v, i) => i + 1);
    },
    sourceType() {
      return this.form.audience.source.type;
    },
    continuous() {
      return this.sourceType === 'continuous';
    },
    filterPayload() {
      const src = this.form.audience.source;
      if (src.type === 'segment' && src.segment_id) {
        const segment = this.segments.find(
          s => s.id === Number(src.segment_id)
        );
        return segment?.query?.payload || [];
      }
      if (src.type === 'label' && src.label) {
        return [
          {
            attribute_key: 'labels',
            filter_operator: 'equal_to',
            values: [src.label],
            query_operator: null,
          },
        ];
      }
      if (src.type === 'event' && this.audienceEventId) {
        return [
          {
            attribute_key: 'event',
            filter_operator: 'equal_to',
            values: [`${this.audienceEventId}:${this.form.event_status}`],
            query_operator: null,
          },
        ];
      }
      if (src.type === 'inactive') {
        return [
          {
            attribute_key: 'inactive_customer',
            filter_operator: 'equal_to',
            values: [`${src.days || 180}:${src.category_id || 'any'}`],
            query_operator: null,
          },
        ];
      }
      if (src.type === 'contracts') {
        const type = (this.form.brief.renew_source || {}).contract_type_id;
        return [
          {
            attribute_key: 'contract_due',
            filter_operator: 'equal_to',
            values: [
              `${Math.max(...this.renewOffsets, 0) || 7}:${type || 'any'}`,
            ],
            query_operator: null,
          },
        ];
      }
      if (src.type === 'served') {
        return [
          {
            attribute_key: 'served_recently',
            filter_operator: 'equal_to',
            values: [String(src.days || 30)],
            query_operator: null,
          },
        ];
      }
      if (src.type === 'campaign') return [];
      return [];
    },
    rulesFor() {
      return n => {
        const tpl = this.templateFor(n);
        return (tpl && (this.form.touches.template_vars || {})[tpl.name]) || {};
      };
    },
    templateFor() {
      return n =>
        (this.inbox?.templates || []).find(
          tpl => tpl.name === this.form.touches.templates[n - 1]
        ) || null;
    },
    // Comunicar: una repetición vacía es el mismo correo del primer mensaje.
    previewEmail() {
      const { emails } = this.form.touches;
      const own = this.repeatsPrevious
        ? emails[sourceOf(emails, this.touchTab, this.kind) - 1] || {}
        : this.currentEmail;
      const first = emails[0] || {};
      return (own.blocks || []).length || !this.isCommunicate ? own : first;
    },
    // Ofrecer: este recordatorio puede repetir el correo anterior (EmailRepeat).
    canRepeat() {
      return this.touchTab > 1 && REPEAT_KINDS.includes(this.kind);
    },
    repeatsPrevious() {
      const { emails } = this.form.touches;
      return repeatsPrevious(emails, this.touchTab, this.kind);
    },
    // El asunto con que sale este correo y, para el ejemplo del campo, el del anterior.
    previewSubject() {
      return this.subjectFor(this.touchTab);
    },
    // Comunicar, Invitar y Ofrecer por correo: insertar imagen y adjuntar archivo, cada correo los suyos.
    richEmail() {
      return this.isEmail && RICH_KINDS.includes(this.kind);
    },
    plainBody() {
      return withoutImages(this.currentEmail.body);
    },
    emailBytes() {
      return weight(this.currentEmail, this.campaignFiles);
    },
    sameAsFirst() {
      return (
        this.isCommunicate &&
        this.touchTab > 1 &&
        !(this.currentEmail.blocks || []).length
      );
    },
    // Lo que ofrece puede salir del producto elegido (al guardar se llena solo).
    previewBrief() {
      const { brief } = this.form;
      if (this.isCommunicate)
        return { ...brief, offer_what: this.communicateWhat() };
      return { ...brief, offer_what: brief.offer_what || this.offerName() };
    },
    currentEmail() {
      return this.form.touches.emails[this.touchTab - 1] || { blocks: [] };
    },
    opener() {
      if (this.isWhatsapp) {
        const tpl = this.templateFor(1);
        return tpl
          ? fillTemplate(
              tpl.body,
              this.rulesFor(1),
              sampleValues(this.previewBrief, this.event)
            )
          : '';
      }
      return withoutImages(this.form.touches.emails[0]?.body)
        .replace(/\{\{\s*contacto\s*\}\}/gi, 'Mario')
        .replace(/\{\{\s*empresa\s*\}\}/gi, 'Grúas del Norte');
    },
    errors() {
      return this.checks.filter(c => c.level === 'error');
    },
    // Contar la audiencia, subir una lista, simular y la prueba real necesitan el canal.
    hasChannel() {
      return !!this.form.inbox_id;
    },
    // «Más tarde» necesita una fecha futura, y el fin va después del inicio.
    // Audiencia por evento: también los recientes (seguimiento después de la expo: asistió, no se presentó).
    audienceEvents() {
      return [
        ...(this.options.events || []),
        ...(this.options.past_events || []),
      ];
    },
    scheduleProblem() {
      const f = this.form;
      const start =
        f.start === 'later' && f.scheduled_for
          ? new Date(f.scheduled_for)
          : new Date();
      if (f.start === 'later' && (!f.scheduled_for || start <= new Date()))
        return this.t('WHEN.NEEDS_FUTURE');
      if (f.ends_at && new Date(f.ends_at) <= start)
        return this.t('WHEN.ENDS_BEFORE');
      return '';
    },
    // La revisión del servidor y, aparte, cómo salieron los Casos (solo avisa; no impide lanzar).
    reviewItems() {
      return this.checks.length ? [...this.checks, this.casesItem] : [];
    },
    // Orden nuevo: cuándo sale ya lo dice LaunchPlan arriba; en la lista solo si está mal.
    planItems() {
      return this.reviewItems.filter(
        i => i.key !== 'window' || i.level === 'error'
      );
    },
    casesItem() {
      const run = this.casesRun;
      const results = Object.values(run?.results || {});
      if (!results.length)
        return {
          key: 'cases',
          level: 'warning',
          text: this.t('CASES.NOT_RUN'),
        };
      if (run.signature !== signatureOf(this.chatPayload()))
        return { key: 'cases', level: 'warning', text: this.t('CASES.STALE') };
      const bad = results.filter(r => !r.ok).length;
      if (!bad && run.total && results.length < run.total)
        return {
          key: 'cases',
          level: 'warning',
          text: this.t('CASES.PARTIAL', { done: results.length, n: run.total }),
        };
      if (bad)
        return {
          key: 'cases',
          level: 'warning',
          text: this.t('CASES.SOME_BAD', { bad, n: results.length }),
        };
      return {
        key: 'cases',
        level: 'ok',
        text: this.t('CASES.ALL_OK', { n: results.length }),
      };
    },
    readyCount() {
      return this.preview?.counts?.ready ?? null;
    },
  },
  watch: {
    // Campaña nueva: al elegir la bandeja nace con sus reglas de envío (descanso, horario, tope, calentar).
    'form.inbox_id'() {
      this.loadInboxRules(!this.campaignId && !this.loading);
    },
    richEmail() {
      this.loadEmailFiles();
    },
    filesVersion() {
      this.loadEmailFiles();
    },
    'form.touches.attempts'(n) {
      const count = Number(n) || 1;
      this.form.touches.templates = this.form.touches.templates.slice(0, count);
      this.form.brief.touch_texts = (this.form.brief.touch_texts || []).slice(
        0,
        count - 1
      );
      while (this.form.touches.emails.length < count) {
        this.form.touches.emails.push({ body: '', blocks: [] });
      }
      this.form.touches.emails = this.form.touches.emails.slice(0, count);
      if (this.touchTab > count) this.touchTab = count;
    },
    // Solo cuando la persona cambia el tipo (no al abrir una campaña guardada).
    'form.brief.kind'(kind) {
      if (this.loading) return;
      this.fixTalk();
      if (kind === 'invite' && this.sourceType === 'segment') {
        this.form.audience.source = { type: 'event' };
      }
      // Invitar: el evento tiene fecha fija, la regla de «no escribirle si otra campaña…» no aplica por omisión.
      if (kind === 'invite') this.form.brief.rest_days = 0;
      // Recordar: los contratos por vencer, con sus toques en 7, 1 y 0 días antes (cada uno según su fecha).
      if (kind === 'renew') {
        this.form.audience.source = { type: 'contracts' };
        this.form.brief.rest_days = 0;
        if (!this.form.brief.renew_source) {
          this.form.brief.renew_source = { offsets: [7, 1, 0] };
        }
        this.form.touches.attempts = this.renewOffsets.length;
        this.form.brief.offer_goal = 'done';
      }
      // Encuesta: la audiencia de entrada es «atendidos en los últimos 30 días».
      if (kind === 'survey') {
        this.form.audience.source = { type: 'served', days: 30 };
        if (!(this.form.brief.survey_items || []).length) {
          this.form.brief.survey_items = [
            { text: '', type: 'scale10', low: 7 },
          ];
        }
      }
      // Comunicar: no se insiste: solo el primer mensaje, sin objetivo (se pueden agregar recordatorios).
      if (kind === 'communicate') {
        this.form.touches.attempts = 1;
        this.touchDefaultsFrom = null;
      }
      // Reactivar: la audiencia de entrada es «no compran desde hace 180 días».
      if (kind === 'reactivate') {
        this.form.audience.source = { type: 'inactive', days: 180 };
        this.loadCategories();
      }
      // Conseguir prospectos (antes Generar citas): lo de inicio es agendar la cita.
      if (kind === 'appointments') this.form.brief.offer_goal = 'appointment';
      // Las reglas de envío de la bandeja dicen qué tipos no llevan descanso.
      if (!this.campaignId) this.applyInboxRules();
      // Conseguir prospectos nueva: por correo lleva los tres botones (agendar / dudas / no); las de antes, sin ellos.
      if (
        kind === 'appointments' &&
        !this.campaignId &&
        !this.form.brief.email_choices
      ) {
        this.$set(this.form.brief, 'email_choices', {
          book: true,
          doubts: true,
          no: true,
        });
      }
      // Y con dos preguntas cortas y la oportunidad prendida (si la cuenta tiene un tipo de venta). Se quitan o cambian.
      if (
        kind === 'appointments' &&
        !this.campaignId &&
        !this.form.brief.lead
      ) {
        this.$set(this.form.brief, 'lead', {
          ask: true,
          questions: [1, 2].map(n =>
            this.$t(`CAMPAIGNS2.APPT_FLOW.LEAD.SUGGESTED_${n}`)
          ),
          opportunity: (this.options.opportunity_types || []).length > 0,
        });
      }
      if (!this.relayChoices.includes(this.form.brief.relay)) {
        [this.form.brief.relay] = this.relayChoices;
      }
      if (!this.goals.includes(this.form.brief.offer_goal)) {
        [this.form.brief.offer_goal] = this.goals;
      }
      this.resetLabels();
    },
    launchKey() {
      if (this.step !== 'review' || this.viewOnly) return;
      clearTimeout(this.recheckTimer);
      if (this.scheduleProblem) return;
      this.rechecking = true;
      this.recheckTimer = setTimeout(() => this.saveAndCheck(), 600);
    },
    'form.brief.offer_goal'() {
      if (!this.loading) this.resetLabels();
    },
    // Comunicar: el primer mensaje y una plantilla (o correo) por cada repetición programada.
    'form.brief.repeats': {
      deep: true,
      handler(list) {
        if (this.isCommunicate)
          this.form.touches.attempts = 1 + (list || []).length;
      },
    },
    // Recordar: un toque por cada día elegido; la muestra se vuelve a contar.
    'form.brief.renew_source': {
      deep: true,
      handler() {
        if (!this.isRenew) return;
        this.form.touches.attempts = this.renewOffsets.length;
      },
    },
    // Si el paso ya no existe en este tipo (Invitar tiene otros pasos), al primero.
    steps: {
      immediate: true,
      handler(list) {
        if (list.includes(this.step)) return;
        // «Volver al modo rápido» en una pestaña que ahí no sale: a la anterior que sí.
        const all = stepsOf(this.kind);
        const before = all
          .slice(0, all.indexOf(this.step) + 1)
          .filter(key => list.includes(key));
        this.step = before.pop() || list[0];
      },
    },
    // Invitar: lo que la ficha sabe del evento sale del evento.
    'form.brief.event_id'() {
      if (this.loading || !this.isInvite || !this.event) return;
      this.form.brief.offer_what = this.event.name;
    },
  },
  async mounted() {
    // Segmentos y etiquetas aparte: si fallan, los vendedores y canales igual se cargan.
    [['customViews/get', FILTER_TYPE_CONTACT], ['labels/get']].forEach(
      ([action, arg]) =>
        Promise.resolve(this.$store.dispatch(action, arg)).catch(() => {})
    );
    window.addEventListener('focus', this.refreshOptions);
    try {
      const { data } = await Motor2CampaignsAPI.formOptions();
      this.options = data;
      const id = this.$route.params.campaignId;
      if (id) await this.load(Number(id));
      else {
        this.applyDefaults();
        this.quick = true;
        if (!KINDS.includes(this.$route.query.kind)) this.showKindPicker = true;
      }
      if (this.campaignId && this.$route.query.step === 'review') {
        this.$nextTick(() => this.go('review'));
      }
    } catch (e) {
      this.loadFailed = !!this.$route.params.campaignId;
      useAlert(this.t('LOAD_ERROR'));
    } finally {
      this.loading = false;
      // Nueva con su tipo: se aplica ya con la pantalla lista (sus valores de fábrica).
      const { kind } = this.$route.query;
      if (!this.campaignId && KINDS.includes(kind)) this.form.brief.kind = kind;
      this.loadInboxRules(!this.campaignId);
      if (this.isReactivate || this.sourceType === 'inactive')
        this.loadCategories();
    }
  },
  beforeDestroy() {
    clearTimeout(this.recheckTimer);
    window.removeEventListener('focus', this.refreshOptions);
  },
  methods: {
    silentGuess(variable, index) {
      return firstSource(this.kind, variable, index);
    },
    silentRules(name) {
      return (this.form.touches.template_vars || {})[name] || {};
    },
    setSilentRules(name, rules) {
      this.form.touches = {
        ...this.form.touches,
        template_vars: {
          ...(this.form.touches.template_vars || {}),
          [name]: rules,
        },
      };
    },
    t(key, params) {
      return this.$t(`CAMPAIGNS2.${key}`, params);
    },
    // Al volver a la pestaña (p. ej. después de crear el vendedor en Agentes listos) se recargan vendedores y canales.
    async refreshOptions() {
      if (this.loading) return;
      try {
        const { data } = await Motor2CampaignsAPI.formOptions();
        this.options = data;
      } catch (e) {
        // se queda lo que había
      }
    },
    go(step) {
      this.step = step;
      if (step === 'audience') this.loadPreview();
      if (step === 'review' && !this.viewOnly) this.saveAndCheck();
    },
    next() {
      const i = this.steps.indexOf(this.step);
      if (i < this.steps.length - 1) this.go(this.steps[i + 1]);
    },
    back() {
      const i = this.steps.indexOf(this.step);
      if (i > 0) this.go(this.steps[i - 1]);
    },
    // Invitar: cuándo y dónde (y de qué trata) para la IA, tomados del evento.
    eventFacts() {
      const e = this.event;
      if (!this.isInvite || !e) return {};
      const when = e.starts_at
        ? new Date(e.starts_at).toLocaleString('es-MX', {
            weekday: 'long',
            day: 'numeric',
            month: 'long',
            hour: '2-digit',
            minute: '2-digit',
          })
        : '';
      const place = [e.location, e.meeting_url].filter(Boolean).join(' · ');
      return {
        when,
        place,
        ...(this.form.brief.facts.agenda || !e.description
          ? {}
          : { agenda: e.description }),
      };
    },
    // «Corregir»: el paso de ese punto de la revisión.
    fixStep(key) {
      return fixStepOf(key, this.kind, this.form.brief.offer_goal);
    },
    // «Corregir» algo que no sale en modo rápido: se enseñan todos los ajustes.
    goFix(step, key) {
      if (/^seller/.test(key) || !this.steps.includes(step)) this.quick = false;
      if (step === 'messages')
        this.messageTab = fixTabOf(key) || this.messageTabs[0];
      this.$nextTick(() => this.go(step));
    },
    messageTabLabel(tab) {
      if (tab === 'info' && this.isSurvey)
        return this.t('MESSAGES.TABS.questions');
      if (this.isCommunicate) return this.t('COMMUNICATE_FLOW.TAB');
      const own = `${this.guideKey}.TABS.${tab}`;
      if (this.$te(`CAMPAIGNS2.${own}`)) return this.t(own);
      return this.t(`MESSAGES.TABS.${tab}`);
    },
    // Comunicar: las repeticiones programadas, hasta 4 (RepeatPlan), como el momento exacto (ISO con zona).
    // Cada repetición va con su plantilla y su correo: se ordenan y se quitan juntos (el primero es el mensaje).
    repeatRows() {
      const { templates, emails } = this.form.touches;
      return (this.form.brief.repeats || []).map((row, i) => ({
        at: row.at,
        template: templates[i + 1] || '',
        email: emails[i + 1] || { body: '', blocks: [] },
      }));
    },
    saveRepeats(rows) {
      const sorted = [...rows].sort((a, b) => new Date(a.at) - new Date(b.at));
      const { touches, brief } = this.form;
      touches.templates = [
        touches.templates[0] || '',
        ...sorted.map(r => r.template),
      ];
      touches.emails = [
        touches.emails[0] || { body: '', blocks: [] },
        ...sorted.map(r => r.email),
      ];
      this.$set(
        brief,
        'repeats',
        sorted.map(r => ({ at: r.at }))
      );
    },
    setStart(changes) {
      Object.assign(this.form, changes);
    },
    // La nueva: al día siguiente de la última (o del primer mensaje), a las 9; sin plantilla propia usa la del primer mensaje.
    addRepeat() {
      const rows = this.repeatRows();
      const first =
        this.form.start === 'later' && this.form.scheduled_for
          ? new Date(this.form.scheduled_for)
          : new Date();
      const last = rows.length ? new Date(rows[rows.length - 1].at) : first;
      const next = new Date(last);
      next.setDate(next.getDate() + 1);
      next.setHours(9, 0, 0, 0);
      this.saveRepeats([
        ...rows,
        {
          at: next.toISOString(),
          template: '',
          email: { body: '', blocks: [] },
        },
      ]);
      // En correo, a su pestaña, para ponerle fecha.
      if (this.isEmail)
        this.$nextTick(() => {
          this.touchTab = this.attempts;
        });
    },
    setRepeat(index, at) {
      this.saveRepeats(
        this.repeatRows().map((row, i) => (i === index ? { ...row, at } : row))
      );
    },
    removeRepeat(index) {
      this.saveRepeats(this.repeatRows().filter((_r, i) => i !== index));
    },
    // Reglas de envío de la bandeja (TrackingCampaigns::SendRules): se enseñan siempre; en una campaña nueva, además
    // se ponen en la campaña (las que ya existen se quedan con lo suyo).
    async loadInboxRules(apply) {
      const inboxId = this.form.inbox_id;
      if (!inboxId) {
        this.inboxRules = null;
        return;
      }
      try {
        const { data } = await CampaignRulesAPI.show(inboxId);
        if (String(this.form.inbox_id) !== String(inboxId)) return;
        this.inboxRules = data.applies ? data.rules : null;
        if (apply) this.applyInboxRules();
      } catch (e) {
        this.inboxRules = null;
      }
    },
    applyInboxRules() {
      const rules = this.inboxRules;
      if (!rules) return;
      const exempt = (rules.rest_exempt || []).includes(this.form.brief.kind);
      this.form.brief.rest_days = exempt ? 0 : Number(rules.rest_days) || 0;
      this.$set(
        this.form.brief,
        'rest_all_channels',
        !!rules.rest_all_channels
      );
      this.form.respect_working_hours = rules.working_hours !== false;
      // Una lista fría trae su propio tope y calentamiento.
      if ((this.form.audience.source || {}).type === 'list') return;
      this.form.daily_cap = rules.daily_cap || '';
      this.form.brief.warmup =
        this.isEmail && !!rules.warmup && !!rules.daily_cap;
    },
    pickKind(kind) {
      this.showKindPicker = false;
      this.$router.replace({ query: { ...this.$route.query, kind } });
      this.form.brief.kind = kind;
    },
    leave() {
      this.$router.push({ name: 'contact_trackings_campaigns' });
    },
    // Viendo una campaña que ya salió, «Volver» regresa a sus resultados.
    goBack() {
      if (this.viewOnly && this.campaignId) {
        this.$router.push({
          name: 'campaigns2_detail',
          params: { campaignId: this.campaignId },
        });
      } else this.leave();
    },
    // Creó o editó el evento sin salir: recarga los eventos y deja elegido ese.
    async onEventSaved(event) {
      await this.refreshOptions();
      if (!event) return;
      this.form.brief.event_id = event.id;
      this.form.brief.offer_what = event.name;
    },
    // Ofrecer: qué es, precio (normal → promoción) y vigencia para la IA, tomados de los productos.
    offerFacts() {
      const rows = (this.form.brief.products || [])
        .map(p => ({ ...p, item: this.offerItems[p.catalog_item_id] }))
        .filter(p => p.item);
      if (!this.offerLike || !rows.length) return {};
      const money = (v, item) =>
        `$${Number(v).toLocaleString('es-MX', { minimumFractionDigits: 2 })} ${
          item.currency || 'MXN'
        }`;
      const facts = {
        what_is: rows
          .map(r =>
            [r.item.name, r.item.description].filter(Boolean).join(': ')
          )
          .join(' · '),
        price: rows
          .map(r =>
            r.promo_price
              ? `${r.item.name}: ${money(r.promo_price, r.item)} (antes ${money(
                  r.item.price,
                  r.item
                )})`
              : `${r.item.name}: ${money(r.item.price, r.item)}`
          )
          .join(' · '),
      };
      // Reactivar: lo que se le ofrece para que vuelva es el incentivo.
      if (this.isReactivate) {
        facts.incentive = facts.price;
        delete facts.price;
        delete facts.what_is;
      }
      if (this.form.brief.valid_until) {
        facts.valid_until = new Date(
          `${this.form.brief.valid_until}T12:00`
        ).toLocaleDateString('es-MX', { day: 'numeric', month: 'long' });
      }
      return facts;
    },
    // Lo que llena {{oferta}}: Comunicar ya no lo pide (2026-12-15), es el nombre de la campaña.
    bodyWhat(f) {
      if (this.isCommunicate) return this.communicateWhat();
      if (this.isInvite && this.event)
        return f.brief.offer_what || this.event.name;
      return f.brief.offer_what || this.offerName();
    },
    communicateWhat() {
      return (
        this.legacyWhat || (this.form.name || '').trim() || this.defaultName()
      );
    },
    offerName() {
      const first = (this.form.brief.products || [])[0];
      const item = first && this.offerItems[first.catalog_item_id];
      if (this.offerLike && item) return item.name;
      if (this.isRenew) {
        const id = (this.form.brief.renew_source || {}).contract_type_id;
        const type = (this.options.contract_types || []).find(
          c => String(c.id) === String(id)
        );
        return type ? type.name : '';
      }
      return '';
    },
    // Ofrecer: la foto del producto como imagen de la campaña (hace falta guardarla primero).
    async attachPhoto(catalogItemId) {
      if (!this.campaignId && !(await this.save())) return;
      try {
        const { data } = await Motor2CampaignsAPI.attachProductPhoto(
          this.campaignId,
          catalogItemId
        );
        this.offerImage(data);
      } catch {
        // se puede subir a mano en «Imágenes y archivos»
      }
    },
    // La foto del producto o el flyer: por correo se ve en el primero (se puede mover o quitar).
    offerImage(file) {
      this.filesVersion += 1;
      const email = this.form.touches.emails[0];
      if (!this.richEmail || !email || !file?.id) return;
      if (!this.campaignFiles.some(f => f.id === file.id))
        this.campaignFiles = [...this.campaignFiles, file];
      if (file.image) {
        if ((email.blocks || []).some(b => b.file === file.id)) return;
        this.setBlocks(1, [newImage(file), ...(email.blocks || [])]);
      } else if (!(email.files || []).includes(file.id)) {
        this.setEmail(1, {
          ...email,
          files: [...(email.files || []), file.id],
        });
      }
    },
    // Los archivos de la campaña; una de antes (sin `files` en sus correos) toma los que salían con el primero.
    async loadEmailFiles() {
      if (!this.campaignId) return;
      try {
        const { data } = await Motor2CampaignsAPI.files(this.campaignId);
        this.campaignFiles = data.files || [];
      } catch (e) {
        return;
      }
      const first = this.form.touches.emails[0];
      if (!this.richEmail || !first || first.files) return;
      const adopted = adopt(first, this.campaignFiles);
      this.setEmail(1, { ...adopted, body: toMarkdown(adopted.blocks) });
    },
    async uploadEmailFile(file) {
      const saved = await this.save();
      if (!saved) return null;
      try {
        const { data } = await Motor2CampaignsAPI.uploadFile(
          this.campaignId,
          file,
          '',
          'email'
        );
        this.campaignFiles = [...this.campaignFiles, data];
        return data;
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('FILES.UPLOAD_ERROR'));
        return null;
      }
    },
    setBlocks(n, blocks) {
      const email = this.form.touches.emails[n - 1];
      const value = { ...email, blocks, body: toMarkdown(blocks) };
      if (onlyImages(blocks) && !value.image_text)
        value.image_text = this.isCommunicate ? 'none' : 'below';
      this.setEmail(n, value);
    },
    // «Información completa» de WhatsApp armada con la oferta (se puede editar).
    // Reactivar: las categorías del Catálogo para acotar «no compran desde N días».
    async loadCategories() {
      if (this.catalogCategories.length) return;
      try {
        const { data } = await CatalogItemsAPI.parameters();
        this.catalogCategories = (data.categories || []).flatMap(c => [
          { id: c.id, label: c.name },
          ...(c.children || []).map(k => ({ id: k.id, label: `· ${k.name}` })),
        ]);
      } catch {
        this.catalogCategories = [];
      }
    },
    setAudienceSource(changes) {
      if (changes.type === 'inactive') this.loadCategories();
      this.form.audience.source = { ...this.form.audience.source, ...changes };
      this.loadPreview();
    },
    // Lo que se ve junto a cada contacto en la muestra (Reactivar y Recordar).
    factLine(c) {
      const f = c.facts || {};
      if ((this.isReactivate || this.winback) && f.last_purchase)
        return this.t('REACT_FLOW.LAST_PURCHASE', {
          what: f.last_purchase,
          days: f.days_since || '—',
        });
      if (f.due_what)
        return this.t('RENEW_FLOW.DUE_LINE', {
          what: f.due_what,
          date: f.due_date || '—',
          amount: f.due_amount || '',
        });
      return '';
    },
    setInviteSource(type) {
      this.setSource(type);
      if (type === 'event') {
        this.form.audience.source = {
          type,
          event_id: this.form.brief.event_id,
        };
        this.loadPreview();
      }
    },
    // Las etiquetas de fábrica del tipo y objetivo (se pueden cambiar en «Respuestas y resultados»).
    resetLabels() {
      const labels = this.kit?.labels?.[this.form.brief.offer_goal];
      this.form.brief.labels = labels ? { ...labels } : {};
      if (
        this.form.brief.offer_goal === 'external' &&
        !this.form.brief.goal_keyword
      ) {
        this.form.brief.goal_keyword = this.kit?.keyword || '';
      }
    },
    // Empieza como tu empresa; no hereda el nombre, el tono ni las indicaciones de la última campaña.
    startAttend() {
      const attend = this.copyAttend(this.options.attend);
      return {
        ...attend,
        display_name: '',
        email_signature: '',
        settings: {
          ...attend.settings,
          tone: 'empresa',
          voice_mode: 'company',
          voice: {},
          business_mode: 'company',
          instructions: '',
        },
      };
    },
    // «Si no sabe algo»: la recomendada de ese tipo si no hay una que le sirva.
    fixTalk() {
      const choices = talkChoices('not_found', this.kind);
      if (!choices.includes(this.form.brief.not_found))
        this.form.brief.not_found = choices[0] || '';
    },
    applyDefaults() {
      this.fixTalk();
      this.form.attend = this.startAttend();
      this.$set(
        this.form.brief,
        'signature_id',
        (this.options.signatures || []).find(s => s.principal)?.id || 'none'
      );
      this.applyTouchDefaults(this.options.touch_defaults);
      [this.form.brief.offer_goal] = this.goals;
      this.resetLabels();
      // Una sola bandeja: queda elegida, salvo WhatsApp sin el módulo «Agentes de IA» (2026-12-16).
      const [only] = this.options.inboxes;
      const locked =
        only &&
        this.$store &&
        /whatsapp/i.test(only.channel_type || '') &&
        !aiAgentsOn(
          this.$store.getters,
          this.$store.getters.getCurrentAccountId
        );
      if (this.options.inboxes.length === 1 && !locked) {
        this.form.inbox_id = only.id;
      }
      this.form.touches.emails = this.touchNumbers.map(() => ({
        body: '',
        blocks: [],
      }));
    },
    // Cuántos toques y cada cuánto: los que tiene configurados el agente (o la última campaña); se pueden cambiar.
    applyTouchDefaults(defaults) {
      if (!defaults || !defaults.attempts) return;
      this.form.touches.attempts = Number(defaults.attempts);
      this.form.touches.every_value =
        Number(defaults.every_value) || this.form.touches.every_value;
      this.form.touches.every_unit =
        defaults.every_unit === 'hours' ? 'hours' : 'days';
      this.touchDefaultsFrom = { from: defaults.from, name: defaults.name };
    },
    async load(id) {
      const { data } = await Motor2CampaignsAPI.show(id);
      // Solo se modifica Guardada: una en curso o terminada abre su tablero (o se ve, sin guardar, con ?view=1).
      if (data.status !== 'saved' && !this.viewOnly) {
        this.$router.replace({
          name: 'campaigns2_detail',
          params: { campaignId: data.id },
        });
        return;
      }
      this.campaignId = data.id;
      this.legacyWhat =
        data.brief?.kind === 'communicate' &&
        data.brief?.offer_what &&
        data.brief.offer_what !== data.name
          ? data.brief.offer_what
          : '';
      const blank = blankForm();
      const questions = [...(data.brief?.survey_questions || []), '', '', ''];
      this.form = {
        ...blank,
        name: data.name,
        attend: this.copyAttend(data.attend || this.options.attend),
        inbox_id: data.inbox_id || '',
        brief: {
          ...blank.brief,
          ...data.brief,
          event_id: data.brief?.event_id || '',
          // Un borrador con «Asunto B» (ya no existe): su texto queda como preencabezado.
          preheader: data.brief?.preheader || data.email_subject_b || '',
          objections: (data.brief?.objections || []).map(o => ({ ...o })),
          facts: { ...(data.brief?.facts || {}) },
          links: (data.brief?.links || []).map(l => ({ ...l })),
          replies: { ...(data.brief?.replies || {}) },
          labels: data.brief?.labels ? { ...data.brief.labels } : null,
          goal_keyword: data.brief?.goal_keyword || '',
          relay: data.brief?.relay || '',
          relay_user_id: data.brief?.relay_user_id || '',
          relay_team_id: data.brief?.relay_team_id || '',
          survey_questions: questions.slice(0, 3),
          touch_texts: [...(data.brief?.touch_texts || [])],
        },
        touches: {
          ...blank.touches,
          ...data.touches,
          templates: data.touches?.templates || [],
          emails: (data.touches?.emails || []).map(e => ({
            body: e.body || '',
            blocks: e.blocks || [],
            clicked_body: e.clicked_body || '',
            ...(e.files ? { files: e.files } : {}),
            ...(e.image_text ? { image_text: e.image_text } : {}),
          })),
        },
        audience: {
          source: data.audience?.source || {
            type: data.mode === 'continuous' ? 'continuous' : 'segment',
          },
          excluded_contact_ids: data.audience?.excluded_contact_ids || [],
          contact_ids: data.audience?.contact_ids || [],
        },
        event_status: data.event_status || 'invited',
        start:
          data.scheduled_for && new Date(data.scheduled_for) > new Date()
            ? 'later'
            : 'now',
        scheduled_for: localInput(data.scheduled_for),
        ends_at: localInput(data.ends_at),
        respect_working_hours: data.respect_working_hours,
        daily_cap: data.daily_cap || '',
        entry_delay_minutes: data.entry_delay_minutes || 0,
        email_subject: data.email_subject || '',
      };
      while (this.form.touches.emails.length < this.attempts) {
        this.form.touches.emails.push({ body: '', blocks: [] });
      }
      this.loadEmailFiles();
      if (this.autoName(data.name)) this.form.name = '';
      if (!this.form.brief.labels) this.resetLabels();
      this.fixTalk(); // un borrador de antes (o del Constructor de Dali) toma la recomendada
      // Encuesta de antes (solo textos): pasa a preguntas con tipo.
      if (
        this.form.brief.kind === 'survey' &&
        !(this.form.brief.survey_items || []).length
      ) {
        this.form.brief.survey_items = this.form.brief.survey_questions
          .filter(q => q.trim())
          .map(text => {
            const ten = /\b[01]\s*(al|a|-)\s*10\b/i.test(text);
            const five = /\b1\s*(al|a|-)\s*5\b/i.test(text);
            if (ten)
              return { text, type: 'scale10', low: data.brief.low_score || 7 };
            if (five) return { text, type: 'scale5', low: 3 };
            return { text, type: 'open', low: null };
          });
      }
    },
    body() {
      const f = this.form;
      return {
        name: f.name.trim() || this.defaultName(),
        attend: f.attend,
        inbox_id: f.inbox_id,
        mode: this.continuous ? 'continuous' : 'batch',
        brief: {
          ...f.brief,
          survey_questions: f.brief.survey_questions.filter(q => q.trim()),
          survey_items: (f.brief.survey_items || []).filter(i =>
            (i.text || '').trim()
          ),
          objections: f.brief.objections.filter(
            o => o.objection.trim() && o.answer.trim()
          ),
          links: (f.brief.links || []).filter(l => (l.url || '').trim()),
          winback: this.winback,
          facts: {
            ...f.brief.facts,
            ...this.eventFacts(),
            ...this.offerFacts(),
          },
          offer_what: this.bodyWhat(f),
        },
        touches: f.touches,
        audience: {
          source: f.audience.source,
          filter_payload: this.filterPayload,
          excluded_contact_ids: f.audience.excluded_contact_ids,
          contact_ids: f.audience.contact_ids || [],
        },
        event_status: f.event_status,
        scheduled_for:
          f.start === 'later' && f.scheduled_for
            ? new Date(f.scheduled_for).toISOString()
            : null,
        ends_at: f.ends_at ? new Date(f.ends_at).toISOString() : null,
        respect_working_hours: f.respect_working_hours,
        daily_cap: f.daily_cap || null,
        entry_delay_minutes: f.entry_delay_minutes || 0,
        email_subject: f.email_subject,
        email_subject_b: '', // ya no hay «Asunto B»: en su lugar, el preencabezado (brief.preheader)
      };
    },
    // El que se arma solo (o el de antes, que se quedaba en «Invitar»): se sigue armando con el evento/producto.
    autoName(name) {
      const title = this.t(`KINDS.${this.kind}.TITLE`);
      return (
        !name ||
        name === 'Campaña sin nombre' ||
        name === title ||
        name.startsWith(`${title} — `)
      );
    },
    defaultName() {
      const what =
        this.kind === 'invite'
          ? this.event?.name
          : this.form.brief.offer_what || this.offerName();
      return [this.t(`KINDS.${this.kind}.TITLE`), what]
        .filter(Boolean)
        .join(' — ')
        .slice(0, 120);
    },
    // Se guarda en cualquier momento (aunque falte el canal): lo que falte lo marca «Revisar y lanzar».
    // Editando (la dirección trae su número) siempre se modifica esa; si no se pudo cargar, no se guarda una copia.
    async save() {
      if (this.viewOnly) {
        useAlert(this.t('VIEW_ONLY'));
        return false;
      }
      if (this.loadFailed) {
        useAlert(this.t('LOAD_ERROR'));
        return false;
      }
      this.campaignId =
        this.campaignId || Number(this.$route.params.campaignId) || null;
      this.saving = true;
      try {
        const { data } = this.campaignId
          ? await Motor2CampaignsAPI.update(this.campaignId, this.body())
          : await Motor2CampaignsAPI.create(this.body());
        const created = !this.campaignId;
        this.campaignId = data.id;
        if (created) await this.loadEmailFiles(); // nace con los archivos del «Vendedor de campaña»
        // El id (no solo true): quien llama lo usa ya, sin esperar a que le llegue el prop campaignId.
        return data.id || true;
      } catch (e) {
        this.checkErrorText = this.errorText(e);
        useAlert(e.response?.data?.error || this.t('SAVE_ERROR'));
        return false;
      } finally {
        this.saving = false;
      }
    },
    async saveDraft() {
      if (await this.save()) {
        useAlert(this.t('SAVED'));
        this.$router.push({ name: 'contact_trackings_campaigns' });
      }
    },
    async saveAndCheck() {
      this.checkError = false;
      this.checkErrorText = '';
      if (!(await this.save())) {
        this.checkError = true;
        this.rechecking = false;
        return;
      }
      try {
        const { data } = await Motor2CampaignsAPI.check(this.campaignId);
        this.checks = data.items || [];
        this.sends = data.sends || '';
        this.asked = data.asked || '';
      } catch (e) {
        this.checkError = true;
        this.checkErrorText = this.errorText(e);
      } finally {
        this.rechecking = false;
      }
    },
    // La causa que regresó el servidor, para enseñarla tal cual («No se pudo revisar la campaña: …»).
    errorText(e) {
      const data = e?.response?.data;
      if (data?.error) return data.error;
      if (data?.message) return data.message;
      if (e?.response?.status)
        return this.t('REVIEW.HTTP_ERROR', { status: e.response.status });
      return e?.message || '';
    },
    async launch() {
      await this.saveAndCheck();
      if (this.errors.length) return;
      this.saving = true;
      try {
        await Motor2CampaignsAPI.launch(this.campaignId);
        // Fuera de horario no sale nada todavía: se dice cuándo (Motor2DateCheck), no «en marcha» a secas.
        const held = this.checks.find(
          c => c.key === 'window' && c.level === 'warning'
        );
        useAlert(
          held ? `${this.t('LAUNCHED_HELD')} ${held.text}` : this.t('LAUNCHED')
        );
        this.$router.push({
          name: 'campaigns2_detail',
          params: { campaignId: this.campaignId },
        });
      } catch (e) {
        if (e.response?.data?.items) this.checks = e.response.data.items;
        useAlert(e.response?.data?.error || this.t('LAUNCH_ERROR'));
      } finally {
        this.saving = false;
      }
    },
    // Vuelve a contar «A quién» (AudienceList hace la consulta y manda sus contadores con @loaded).
    loadPreview() {
      if (this.continuous || !this.filterPayload.length || !this.hasChannel) {
        this.preview = null;
        return;
      }
      this.audienceKey += 1;
    },
    setSource(type) {
      if (type === 'list' && !this.isEmail)
        this.form.inbox_id = this.emailInboxes[0]?.id || '';
      this.form.audience.source = { type };
      this.form.audience.excluded_contact_ids = [];
      this.loadPreview();
    },
    setExcluded(list) {
      this.form.audience.excluded_contact_ids = list;
      this.loadPreview();
    },
    setTemplate(n, name) {
      const list = [...this.form.touches.templates];
      list[n - 1] = name;
      this.form.touches.templates = list;
    },
    // «Redactar con Dali» en correo: los bloques del correo y, en el primero, el asunto y el preencabezado.
    useDaliEmail({ blocks, subject, preheader }) {
      // Las imágenes que ya tenía se quedan: arriba si empezaba con ellas; si no, abajo.
      const old = this.currentEmail.blocks || [];
      const text = old.findIndex(b => !isInserted(b));
      const top = (text < 0 ? old : old.slice(0, text)).filter(isInserted);
      const rest = old.filter(b => isInserted(b) && !top.includes(b));
      const list = [...top, ...(blocks || []).map(b => ({ ...b })), ...rest];
      this.setEmail(this.touchTab, {
        ...this.currentEmail,
        blocks: list,
        body: toMarkdown(list),
      });
      if (this.touchTab === 1 && subject) {
        this.form.email_subject = subject;
        if (preheader) this.$set(this.form.brief, 'preheader', preheader);
      }
    },
    subjectFor(n) {
      const { emails } = this.form.touches;
      return subjectOf(emails, n, this.kind, this.form.email_subject);
    },
    setAttached(n, files) {
      this.setEmail(n, { ...this.form.touches.emails[n - 1], files });
    },
    setEmail(n, value) {
      const list = [...this.form.touches.emails];
      list[n - 1] = value;
      this.form.touches.emails = list;
    },
    async uploadList() {
      if (!this.listFile) return;
      if (!(await this.save())) return;
      this.uploading = true;
      try {
        const { data } = await Motor2CampaignsAPI.uploadList(
          this.campaignId,
          this.listFile,
          this.listName,
          this.listDays
        );
        this.listInfo = data.list;
        this.form.audience = {
          ...this.form.audience,
          source: data.campaign.audience.source,
          contact_ids: data.campaign.audience.contact_ids,
        };
        if (!this.form.daily_cap) this.form.daily_cap = 200;
        this.form.brief.warmup = true;
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('LIST.ERROR'));
      } finally {
        this.uploading = false;
      }
    },
    // Con solo imágenes, en la prueba se dice dónde va el texto que escribe la IA.
    testBody() {
      const { body } = this.currentEmail;
      if (!this.richEmail || !aiWrites(this.currentEmail)) return body;
      const note = `_${this.t('EMAIL.AI_PREVIEW')}_`;
      return this.currentEmail.image_text === 'above'
        ? `${note}\n\n${body}`
        : `${body}\n\n${note}`;
    },
    async sendTestEmail() {
      const to = (this.testTo || '').trim() || this.currentUserEmail;
      if (!EMAIL_PATTERN.test(to)) {
        useAlert(this.t('EMAIL.TEST_TO_INVALID'));
        return;
      }
      this.sendingTest = true;
      try {
        const { data } = await Motor2CampaignsAPI.testEmail({
          to,
          campaign_id: this.campaignId,
          email_signature: this.form.attend?.email_signature,
          subject: this.form.email_subject,
          body: this.testBody(),
          ...(this.richEmail ? { files: this.currentEmail.files || [] } : {}),
          // Conseguir prospectos: los botones del correo como están en la pantalla (sin guardar).
          ...(this.form.brief.kind === 'appointments'
            ? {
                email_choices: this.form.brief.email_choices || null,
                appointment_type_id:
                  (this.form.attend?.settings || {}).appointment_type_id ||
                  null,
              }
            : {}),
        });
        useAlert(this.t('EMAIL.TEST_SENT', { email: data.sent_to }));
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('EMAIL.TEST_ERROR'));
      } finally {
        this.sendingTest = false;
      }
    },
    // «Probar»: con «Cómo atiende» y la oferta de la pantalla (sin guardar).
    chatPayload() {
      return {
        campaign_id: this.campaignId,
        brief: this.body().brief,
        attend: this.form.attend,
        opener: this.opener,
      };
    },
    setClickedBody(value) {
      this.setEmail(this.touchTab, {
        ...this.currentEmail,
        clicked_body: value,
      });
    },
    copyAttend(attend) {
      const base = attend || {
        display_name: '',
        sources: [],
        email_signature: '',
        settings: {},
      };
      return JSON.parse(
        JSON.stringify({ ...base, settings: base.settings || {} })
      );
    },
    levelClass(level) {
      return {
        ok: 'text-green-700 dark:text-green-400',
        warning: 'text-amber-700 dark:text-amber-400',
        error: 'text-red-600',
      }[level];
    },
    levelIcon(level) {
      return {
        ok: 'checkmark-circle',
        warning: 'warning',
        error: 'dismiss-circle',
      }[level];
    },
  },
};
</script>

<template>
  <div class="flex flex-col w-full h-full min-h-0 p-4 overflow-hidden">
    <div
      class="flex flex-wrap items-start justify-between gap-3 mb-2 shrink-0 sm:flex-nowrap"
    >
      <div class="flex items-start gap-2">
        <woot-sidemenu-icon />
        <div>
          <!-- Nueva/Modificar + tipo + nombre de la campaña (editable aquí mismo) -->
          <div class="flex flex-wrap items-center gap-2">
            <h1
              class="m-0 text-xl font-bold text-slate-800 dark:text-slate-100"
            >
              {{ pageTitle }}
            </h1>
            <template v-if="!showKindPicker && !loading">
              <span
                class="px-2 py-0.5 text-xs font-semibold rounded-full bg-woot-50 text-woot-700 dark:bg-woot-900/30 dark:text-woot-200"
              >
                {{ t(`KINDS.${kind}.TITLE`) }}
              </span>
              <span
                v-show="form.name || form.brief.offer_what || offerName()"
                class="text-base font-semibold text-slate-700 dark:text-slate-200"
              >
                {{ form.name || defaultName() }}
              </span>
            </template>
          </div>
          <p
            v-if="showKindPicker || loading"
            class="m-0 mt-1 text-sm text-slate-600 dark:text-slate-400"
          >
            {{ t('SUBTITLE') }}
          </p>
          <p
            v-if="!loading && !showKindPicker"
            class="m-0 text-xs text-slate-500"
          >
            {{ quickText }}
          </p>
        </div>
      </div>
      <div class="flex flex-wrap items-center justify-end gap-2 sm:shrink-0">
        <woot-button
          v-if="!loading && !showKindPicker"
          variant="smooth"
          size="small"
          data-test="quick-mode"
          @click="quick = !quick"
        >
          {{
            quick
              ? $t('READY_AGENTS.QUICK.SHOW_ALL')
              : $t('READY_AGENTS.QUICK.BACK')
          }}
        </woot-button>
        <woot-button
          variant="smooth"
          color-scheme="secondary"
          icon="chevron-left"
          @click="goBack"
        >
          {{ viewOnly ? t('VIEW_BACK') : t('BACK') }}
        </woot-button>
      </div>
    </div>

    <p v-if="loading" class="text-sm text-slate-500">{{ t('LOADING') }}</p>
    <template v-else>
      <p
        v-if="viewOnly"
        class="p-3 m-0 mb-2 text-sm rounded-lg shrink-0 bg-amber-50 text-amber-800 dark:bg-amber-900/20 dark:text-amber-200"
      >
        {{ t('VIEW_BANNER') }}
      </p>
      <WizardTabs
        :steps="steps"
        :current="step"
        :labels="stepLabels"
        @go="go"
      />
      <div
        v-read-only="viewOnly"
        class="grid flex-1 min-h-0 grid-cols-1 gap-6 pt-3 overflow-y-auto md:grid-cols-5 md:overflow-hidden"
      >
        <!-- Izquierda: el paso (Invitar: a lo ancho donde no hace falta la vista previa) -->
        <div
          class="flex flex-col gap-3 pr-1 md:overflow-y-auto"
          :class="showSide ? 'md:col-span-3' : 'md:col-span-5 max-w-4xl'"
        >
          <p class="m-0 text-xs text-slate-500">
            {{ stepHint }}
          </p>

          <!-- La campaña: su nombre, por dónde sale y lo propio de cada tipo -->
          <CampaignBasics
            v-if="step === 'campaign'"
            :name.sync="form.name"
            :default-name="defaultName()"
            :inbox-id.sync="form.inbox_id"
            :inboxes="options.inboxes"
            :switch-key="channelSwitchKey"
            :what.sync="form.brief.offer_what"
            :no-what="hasGoal || isCommunicate"
            :name-hint="
              isCommunicate
                ? t('COMMUNICATE_FLOW.CAMPAIGN.NAME_HINT_COMMUNICATE')
                : ''
            "
          />
          <!-- Invitar: el evento, en «La campaña», y «Cómo confirma» -->
          <InviteEvent
            v-if="isInvite && (step === 'campaign' || step === 'confirm')"
            :part="step === 'campaign' ? 'event' : 'confirm'"
            :brief.sync="form.brief"
            :events="options.events"
            :event="event"
            :kit="kit"
            :goals="goals"
            @eventSaved="onEventSaved"
          />
          <!-- Ofrecer y Reactivar: qué ofreces (Catálogo o flyer), la promoción y la vigencia -->
          <OfferProducts
            v-if="step === 'campaign' && withProducts"
            :kind="kind"
            :brief.sync="form.brief"
            :kit="kit"
            :campaign-id="campaignId"
            :save="save"
            @photo="attachPhoto"
            @catalog="offerItems = { ...$event }"
            @files="offerImage"
          />
          <!-- Generar citas: qué hace la empresa, el gancho y su vigencia -->
          <AppointmentsPitch
            v-if="step === 'campaign' && isAppointments"
            :brief.sync="form.brief"
          />
          <!-- Recordar: de qué contratos · Encuesta: las preguntas -->
          <RenewDue
            v-if="step === 'campaign' && isRenew"
            part="type"
            :brief.sync="form.brief"
            :contract-types="options.contract_types || []"
          />
          <SurveyQuestions
            v-if="step === 'campaign' && isSurvey"
            :brief.sync="form.brief"
          />
          <!-- Qué sabe: los datos, las preguntas y las ligas; con todos los ajustes, precios y fuentes -->
          <template v-if="step === 'knows' && hasGoal">
            <CampaignKnowledge
              :brief.sync="form.brief"
              :kind="kind"
              :kit="kit"
              :event="event"
              :hidden-facts="hiddenFacts"
            />
            <section
              v-if="!quick && !isSurvey && form.attend"
              class="p-3 border rounded-md border-slate-100 dark:border-slate-700"
              data-test="offer-sources"
            >
              <CampaignAttend
                v-model="form.attend"
                section="knows"
                :prices-last="kind === 'invite'"
                :sources="options.sources || []"
              />
            </section>
          </template>
          <CommunicateKnows
            v-if="step === 'knows' && isCommunicate"
            :brief.sync="form.brief"
            :canned="cannedAbout"
          />
          <CampaignFiles
            v-if="step === 'files'"
            :key="`files${filesVersion}`"
            :campaign-id="campaignId"
            :save="save"
            :kind="kind"
            :is-email="isEmail"
            :talk-only="richEmail"
          />
          <CampaignCompany
            v-if="step === 'business' && form.attend"
            v-model="form.attend"
            :is-email="isEmail"
          />

          <!-- Encuesta · Si califica bajo -->
          <SurveyLow
            v-if="step === 'low'"
            :brief.sync="form.brief"
            :kit="kit"
            :users="options.users"
            :teams="options.teams"
            :case-types="options.case_types || []"
          />

          <!-- Ofrecer y Reactivar · Cuando le interesa: el objetivo y lo que hace la IA -->
          <OfferInterest
            v-if="step === 'interest'"
            :brief.sync="form.brief"
            :attend.sync="form.attend"
            :kit="kit"
            :users="options.users"
            :teams="options.teams"
            :calendar-users="options.calendar_users || []"
            :sources="options.sources || []"
            :templates="inboxTemplates"
            :inbox-ids="campaignInboxIds"
            :quick="quick"
            :is-email="isEmail"
            :offer-items="offerItems"
            :opportunity-types="options.opportunity_types || []"
            :auto-pick="!campaignId && !interestPicked"
            @picked="interestPicked = true"
          />

          <!-- Recordar · Cómo se paga -->
          <RenewPay
            v-if="step === 'pay'"
            :brief.sync="form.brief"
            :kit="kit"
            :users="options.users"
            :teams="options.teams"
          />
          <template v-if="step === 'audience'">
            <span v-if="audienceTypes.length > 1" class="field-label">
              {{ t(`${guideKey}.WHO`) }}
            </span>
            <div v-if="audienceTypes.length > 1" class="flex flex-wrap gap-2">
              <button
                v-for="type in audienceTypes"
                :key="type"
                type="button"
                class="px-3 py-1.5 text-sm border rounded-full"
                :class="
                  sourceType === type
                    ? 'border-woot-500 text-woot-700 bg-woot-25 dark:bg-woot-900/20'
                    : 'border-slate-200 dark:border-slate-600 text-slate-600 dark:text-slate-300'
                "
                @click="
                  isInvite
                    ? setInviteSource(type)
                    : type === 'inactive'
                    ? setAudienceSource({ type, days: 180 })
                    : type === 'served'
                    ? setAudienceSource({ type, days: 30 })
                    : setSource(type)
                "
              >
                {{ t(`AUDIENCE.${type}`) }}
              </button>
            </div>
            <p v-if="sourceType === 'campaign'" class="m-0 text-sm">
              {{
                t('AUDIENCE.FROM_CAMPAIGN', {
                  n: (form.audience.contact_ids || []).length,
                })
              }}
            </p>
            <!-- Encuesta: los que atendimos en los últimos N días -->
            <label v-if="sourceType === 'served'" class="block">
              <span class="field-label">{{ t('SURVEY_FLOW.DAYS') }}</span>
              <input
                :value="form.audience.source.days || 30"
                type="number"
                min="1"
                max="365"
                class="!mb-0 !w-40"
                @change="
                  setAudienceSource({ days: Number($event.target.value) || 30 })
                "
              />
              <span class="block text-xs text-slate-500">
                {{ t('SURVEY_FLOW.DAYS_HINT') }}
              </span>
            </label>
            <!-- Reactivar: no compran desde hace N días (y, si quieres, de una categoría) -->
            <div
              v-if="sourceType === 'inactive'"
              class="grid grid-cols-1 gap-2 sm:grid-cols-2"
            >
              <label class="block">
                <span class="field-label">{{ t('REACT_FLOW.DAYS') }}</span>
                <input
                  :value="form.audience.source.days || 180"
                  type="number"
                  min="1"
                  max="3650"
                  class="!mb-0"
                  @change="
                    setAudienceSource({
                      days: Number($event.target.value) || 180,
                    })
                  "
                />
              </label>
              <label class="block">
                <span class="field-label">{{ t('REACT_FLOW.CATEGORY') }}</span>
                <select
                  :value="form.audience.source.category_id || ''"
                  class="!mb-0"
                  @change="
                    setAudienceSource({ category_id: $event.target.value })
                  "
                >
                  <option value="">{{ t('REACT_FLOW.ANY_CATEGORY') }}</option>
                  <option
                    v-for="cat in catalogCategories"
                    :key="cat.id"
                    :value="cat.id"
                  >
                    {{ cat.label }}
                  </option>
                </select>
              </label>
              <p class="m-0 text-xs text-slate-500 sm:col-span-2">
                {{ t('REACT_FLOW.DAYS_HINT') }}
              </p>
            </div>
            <label v-if="sourceType === 'segment'" class="block">
              <span class="field-label">{{ t('AUDIENCE.SEGMENT') }}</span>
              <select
                v-model="form.audience.source.segment_id"
                @change="loadPreview"
              >
                <option :value="undefined">{{ t('AUDIENCE.PICK') }}</option>
                <option v-for="s in segments" :key="s.id" :value="s.id">
                  {{ s.name }}
                </option>
              </select>
              <span v-if="!segments.length" class="text-xs text-amber-700">
                {{ t('AUDIENCE.NO_SEGMENTS') }}
              </span>
            </label>
            <label v-if="sourceType === 'label'" class="block">
              <span class="field-label">{{ t('AUDIENCE.LABEL') }}</span>
              <select
                v-model="form.audience.source.label"
                @change="loadPreview"
              >
                <option :value="undefined">{{ t('AUDIENCE.PICK') }}</option>
                <option v-for="l in labels" :key="l.id" :value="l.title">
                  {{ l.title }}
                </option>
              </select>
            </label>
            <div
              v-if="sourceType === 'event'"
              class="grid grid-cols-1 gap-2 sm:grid-cols-2"
            >
              <label class="block">
                <span class="field-label">{{ t('AUDIENCE.EVENT_OF') }}</span>
                <select
                  :value="audienceEventId"
                  @change="
                    form.audience.source = {
                      ...form.audience.source,
                      event_id: $event.target.value,
                    };
                    loadPreview();
                  "
                >
                  <option value="">{{ t('OFFER.EVENT_PICK') }}</option>
                  <option v-for="e in audienceEvents" :key="e.id" :value="e.id">
                    {{ e.name }}
                  </option>
                </select>
              </label>
              <label class="block">
                <span class="field-label">{{ t('AUDIENCE.ATTENDEES') }}</span>
                <select v-model="form.event_status" @change="loadPreview">
                  <option v-for="s in attendeeStatuses" :key="s" :value="s">
                    {{ t(`AUDIENCE.STATUS.${s}`) }}
                  </option>
                </select>
              </label>
            </div>
            <p v-if="continuous" class="m-0 text-sm text-slate-600">
              {{ t('AUDIENCE.CONTINUOUS_HINT') }}
            </p>

            <!-- Lista fría de correos: solo correo; sus contactos nuevos quedan en cuarentena -->
            <div
              v-if="isList"
              class="flex flex-col gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-700"
            >
              <p class="m-0 text-xs text-slate-600 dark:text-slate-300">
                {{ t('LIST.HINT') }}
              </p>
              <p class="m-0 text-xs text-amber-700">
                {{ t('LIST.ONLY_EMAIL') }}
              </p>
              <label class="block">
                <span class="field-label">{{ t('LIST.INBOX') }}</span>
                <select v-model="form.inbox_id">
                  <option value="">{{ t('MESSAGES.CHANNEL_PICK') }}</option>
                  <option v-for="i in emailInboxes" :key="i.id" :value="i.id">
                    {{ i.name }}
                  </option>
                </select>
                <span
                  v-if="!emailInboxes.length"
                  class="block text-xs text-red-600"
                >
                  {{ t('LIST.NO_EMAIL_INBOX') }}
                </span>
              </label>
              <template v-if="isEmail">
                <div class="grid grid-cols-1 gap-2 sm:grid-cols-2">
                  <label class="block">
                    <span class="field-label">{{ t('LIST.NAME') }}</span>
                    <input
                      v-model="listName"
                      type="text"
                      maxlength="160"
                      :placeholder="t('LIST.NAME_PLACEHOLDER')"
                    />
                  </label>
                  <label class="block">
                    <span class="field-label">{{ t('LIST.CLEANUP') }}</span>
                    <input
                      v-model.number="listDays"
                      type="number"
                      min="1"
                      max="365"
                    />
                  </label>
                </div>
                <p class="m-0 text-xs text-slate-500">
                  {{ t('LIST.COLUMNS') }}
                </p>
                <div class="flex flex-wrap items-center gap-2">
                  <input
                    type="file"
                    accept=".csv,text/csv"
                    class="!mb-0 text-sm"
                    @change="listFile = $event.target.files[0] || null"
                  />
                  <woot-button
                    size="small"
                    icon="arrow-upload"
                    :is-loading="uploading"
                    :disabled="!listFile || !hasChannel"
                    @click="uploadList"
                  >
                    {{ t('LIST.UPLOAD') }}
                  </woot-button>
                </div>
                <p v-if="!hasChannel" class="m-0 text-xs text-amber-700">
                  {{ t('LIST.NEEDS_SELLER') }}
                </p>
              </template>
              <div
                v-if="listInfo"
                class="p-2 text-sm rounded-md bg-slate-25 dark:bg-slate-800"
              >
                <p class="m-0 font-medium">
                  {{
                    t('LIST.RESULT', {
                      rows: listInfo.rows,
                      valid: listInfo.valid,
                      created: listInfo.created,
                      existing: listInfo.existing,
                    })
                  }}
                </p>
                <p
                  v-for="(n, reason) in listInfo.discarded"
                  :key="reason"
                  class="m-0 text-xs text-slate-500"
                >
                  {{ t(`LIST.DISCARDED.${reason}`, { n }) }}
                </p>
              </div>
              <p v-else-if="form.audience.source.list_id" class="m-0 text-sm">
                {{
                  t('LIST.LOADED', {
                    name: form.audience.source.name,
                    n: (form.audience.contact_ids || []).length,
                  })
                }}
              </p>
            </div>

            <!-- Cuántos le llegan y quiénes se excluyen -->
            <div
              v-if="!continuous && !isList && sourceType !== 'campaign'"
              class="p-3 rounded-md bg-slate-25 dark:bg-slate-800"
            >
              <p v-if="!hasChannel" class="m-0 text-xs text-amber-700">
                {{ t('AUDIENCE.NEEDS_CHANNEL') }}
              </p>
              <AudienceList
                v-else-if="filterPayload.length"
                :reload-key="audienceKey"
                :payload="filterPayload"
                :inbox-id="form.inbox_id"
                :excluded="form.audience.excluded_contact_ids"
                :facts="previewFacts"
                :is-whatsapp="isWhatsapp"
                :fact-line="factLine"
                @update:excluded="setExcluded"
                @loaded="preview = $event"
                @loading="previewLoading = $event"
              />
              <p v-else class="m-0 text-xs text-slate-500">
                {{ t('AUDIENCE.PICK_FIRST') }}
              </p>
            </div>
            <!-- Reglas de envío (de la bandeja; TrackingCampaigns::SendRules): siempre a la vista -->
            <p
              v-if="inbox"
              class="p-3 m-0 text-xs rounded-md bg-slate-50 text-slate-700 dark:bg-slate-800 dark:text-slate-200"
              data-test="send-rules"
            >
              <span class="font-medium">{{ t('SEND_RULES.TITLE') }}</span>
              {{ sendRulesText }}
              <span class="block mt-1 text-slate-500">
                {{
                  t(quick ? 'SEND_RULES.FROM_QUICK' : 'SEND_RULES.FROM', {
                    inbox: inbox.name,
                  })
                }}
              </span>
            </p>
            <template v-if="!quick">
              <label
                class="flex flex-wrap items-center gap-2 mb-0 text-sm"
                data-test="rest-days"
              >
                {{ t('LAUNCH_PLAN.REST') }}
                <input
                  v-model.number="form.brief.rest_days"
                  type="number"
                  min="0"
                  max="90"
                  class="!mb-0 !w-20"
                />
                {{ t('LAUNCH_PLAN.REST_DAYS') }}
              </label>
              <label
                class="flex items-center gap-2 mb-0 text-sm"
                data-test="rest-all-channels"
              >
                <input
                  type="checkbox"
                  :checked="!!form.brief.rest_all_channels"
                  @change="
                    $set(form.brief, 'rest_all_channels', $event.target.checked)
                  "
                />
                {{ t('SEND_RULES.ALL_CHANNELS') }}
              </label>
            </template>
          </template>

          <!-- 4 · Mensajes -->
          <template v-if="step === 'messages'">
            <p
              v-if="channelSwitchKey"
              class="p-3 m-0 text-xs rounded-lg bg-amber-50 text-amber-800 dark:bg-amber-900/20 dark:text-amber-200"
            >
              {{ t(`CHANNEL_SWITCH.${channelSwitchKey}`) }}
            </p>
            <p v-if="!inbox" class="m-0 text-xs text-slate-500">
              {{ t('MESSAGES.PICK_CHANNEL_FIRST') }}
            </p>
            <!-- Sin canal, se elige aquí mismo (está en «La campaña») -->
            <ChannelSelect
              v-if="!inbox"
              v-model="form.inbox_id"
              :inboxes="options.inboxes"
            />
            <p v-if="isList && !isEmail" class="m-0 text-xs text-red-600">
              {{ t('LIST.ONLY_EMAIL') }}
            </p>
            <!-- Sub-pestañas: si no contesta · cuando le interesa · lo de cada tipo -->
            <div
              v-if="inbox && messageTabs.length > 1"
              class="flex flex-wrap gap-1 border-b border-slate-100 dark:border-slate-700"
            >
              <button
                v-for="tab in messageTabs"
                :key="tab"
                type="button"
                class="px-3 py-1.5 -mb-px text-sm !border-0 !border-b-2 !border-solid !rounded-none !bg-transparent"
                :class="
                  currentMessageTab === tab
                    ? 'border-woot-500 text-woot-700 dark:text-woot-300 font-medium'
                    : 'border-transparent text-slate-600 dark:text-slate-300'
                "
                data-view-ok
                @click="messageTab = tab"
              >
                {{ messageTabLabel(tab) }}
              </button>
            </div>

            <!-- Apertura y toques (WhatsApp) / Correos -->
            <template
              v-if="
                inbox &&
                (currentMessageTab === 'touches' ||
                  currentMessageTab === 'emails')
              "
            >
              <label
                v-if="form.attend"
                class="block mb-0"
                data-test="display-name"
              >
                <span class="field-label">
                  {{ t('ATTEND.DISPLAY_NAME') }}
                </span>
                <input
                  v-model="form.attend.display_name"
                  type="text"
                  maxlength="30"
                  class="!mb-0"
                  :placeholder="t('ATTEND.DISPLAY_NAME_PLACEHOLDER')"
                />
                <span class="block text-xs text-slate-500">
                  {{
                    isEmail
                      ? t('COMMUNICATE_FLOW.SENDER_EMAIL')
                      : t('COMMUNICATE_FLOW.SENDER_WHATSAPP')
                  }}
                </span>
              </label>
              <!-- Recordar: los mensajes salen en sus días antes de vencer (no «cada N días») -->
              <RenewDue v-if="isRenew" part="days" :brief.sync="form.brief" />
              <template v-else-if="!isCommunicate">
                <div class="flex flex-wrap items-center gap-2 text-sm">
                  {{ t('MESSAGES.TOUCHES') }}
                  <select v-model.number="followUps" class="!mb-0 !w-20">
                    <option v-for="n in [0, 1, 2, 3, 4, 5]" :key="n" :value="n">
                      {{ n }}
                    </option>
                  </select>
                  <template v-if="followUps">
                    {{ t('MESSAGES.EVERY') }}
                    <input
                      v-model.number="form.touches.every_value"
                      type="number"
                      min="1"
                      max="30"
                      class="!mb-0 !w-16"
                    />
                    <select
                      v-model="form.touches.every_unit"
                      class="!mb-0 !w-28"
                    >
                      <option value="hours">{{ t('MESSAGES.HOURS') }}</option>
                      <option value="days">{{ t('MESSAGES.DAYS') }}</option>
                    </select>
                  </template>
                </div>
                <p class="m-0 text-xs text-slate-500">
                  {{ t('MESSAGES.TOUCHES_HINT') }}
                </p>
                <p v-if="touchDefaultsFrom" class="m-0 text-xs text-slate-500">
                  {{ touchDefaultsText }}
                </p>
              </template>

              <p
                v-if="isCommunicate && isWhatsapp"
                class="p-2 m-0 text-xs rounded-md bg-slate-25 text-slate-600 dark:bg-slate-800 dark:text-slate-300"
                data-test="flyer-hint"
              >
                {{ t('COMMUNICATE_FLOW.FLYER_WHATSAPP') }}
              </p>
              <WhatsappFlow
                v-if="isWhatsapp"
                :touches.sync="form.touches"
                :brief.sync="form.brief"
                :what="previewBrief.offer_what"
                :templates="inbox.templates"
                :attempts="attempts"
                :kind="kind"
                :event="event"
                :links="form.brief.links"
                part="touches"
                :campaign-id="campaignId"
                :save="save"
              >
                <template v-if="!isRenew" #start>
                  <StartDate
                    :start="form.start"
                    :at="form.scheduled_for"
                    @change="setStart"
                  />
                </template>
                <template v-if="isCommunicate" #repeat="{ index }">
                  <RepeatDate
                    :at="((form.brief.repeats || [])[index] || {}).at"
                    @change="setRepeat(index, $event)"
                    @remove="removeRepeat(index)"
                  />
                </template>
              </WhatsappFlow>

              <template v-if="isEmail">
                <div
                  v-if="emailFrom.from"
                  class="p-2 text-xs rounded-lg bg-slate-50 dark:bg-slate-800"
                >
                  <p
                    class="m-0 text-xs font-medium text-slate-700 dark:text-slate-200"
                  >
                    {{ t('EMAIL.FROM_PREVIEW', { from: emailFrom.from }) }}
                  </p>
                  <p class="m-0 text-xs text-slate-500">
                    {{
                      emailFrom.professional
                        ? t('EMAIL.FROM_PROFESSIONAL_HINT')
                        : t('EMAIL.FROM_HINT')
                    }}
                  </p>
                </div>
                <div class="grid grid-cols-1 gap-2 sm:grid-cols-2">
                  <label class="block">
                    <span class="field-label">{{ t('EMAIL.SUBJECT') }}</span>
                    <input
                      v-model="form.email_subject"
                      type="text"
                      maxlength="150"
                      :placeholder="
                        t(
                          isCommunicate
                            ? 'EMAIL.SUBJECT_PLACEHOLDER_communicate'
                            : 'EMAIL.SUBJECT_PLACEHOLDER'
                        )
                      "
                    />
                  </label>
                  <label class="block">
                    <span class="field-label">{{ t('EMAIL.PREHEADER') }}</span>
                    <input
                      :value="form.brief.preheader"
                      type="text"
                      maxlength="150"
                      :placeholder="t('EMAIL.PREHEADER_PLACEHOLDER')"
                      data-test="preheader"
                      @input="
                        $set(form.brief, 'preheader', $event.target.value)
                      "
                    />
                    <span class="block text-xs text-slate-500">
                      {{ t('EMAIL.PREHEADER_HINT') }}
                    </span>
                  </label>
                </div>
                <div class="flex flex-wrap gap-2">
                  <button
                    v-for="n in touchNumbers"
                    :key="n"
                    type="button"
                    class="px-3 py-1 text-xs border rounded-full"
                    :class="
                      touchTab === n
                        ? 'border-woot-500 text-woot-700'
                        : 'border-slate-200 dark:border-slate-600 text-slate-600'
                    "
                    data-view-ok
                    @click="touchTab = n"
                  >
                    {{
                      n === 1
                        ? t('EMAIL.FIRST')
                        : isCommunicate
                        ? t('FLOW.REPEAT_TITLE', { n: n - 1 })
                        : t('EMAIL.TOUCH', { n: n - 1 })
                    }}
                  </button>
                </div>
                <StartDate
                  v-if="!isRenew && touchTab === 1"
                  :start="form.start"
                  :at="form.scheduled_for"
                  @change="setStart"
                />
                <template v-if="isCommunicate && touchTab > 1">
                  <RepeatDate
                    :at="((form.brief.repeats || [])[touchTab - 2] || {}).at"
                    @change="setRepeat(touchTab - 2, $event)"
                    @remove="removeRepeat(touchTab - 2)"
                  />
                </template>
                <EmailRepeat
                  v-if="canRepeat"
                  :key="`repeat${touchTab}`"
                  :value="currentEmail"
                  :subject="subjectFor(touchTab - 1)"
                  @input="setEmail(touchTab, $event)"
                />
                <DaliWriter
                  v-if="!repeatsPrevious"
                  :key="`dali${touchTab}`"
                  target="email"
                  :number="touchTab"
                  :current="plainBody"
                  :campaign-id="campaignId"
                  :save="save"
                  @use="useDaliEmail"
                />
                <EmailEditor
                  v-if="!repeatsPrevious"
                  :key="touchTab"
                  :value="currentEmail"
                  :same-as-first="isCommunicate && touchTab > 1"
                  :signature="textSignature"
                  :vars="emailVars"
                  :rich="richEmail"
                  :files="campaignFiles"
                  :upload="uploadEmailFile"
                  :default-text="isCommunicate ? 'none' : 'below'"
                  @input="setEmail(touchTab, $event)"
                />
                <EmailAttachments
                  v-if="richEmail && !sameAsFirst && !repeatsPrevious"
                  :value="currentEmail.files || []"
                  :files="campaignFiles"
                  :bytes="emailBytes"
                  :upload="uploadEmailFile"
                  @input="setAttached(touchTab, $event)"
                />
                <SignaturePicker
                  :value="form.brief.signature_id || ''"
                  :signatures="options.signatures || []"
                  :has-text="hasTextSignature"
                  @input="$set(form.brief, 'signature_id', $event)"
                />
                <label
                  v-if="touchTab > 1 && !isCommunicate && !repeatsPrevious"
                  class="block"
                >
                  <span class="field-label">{{ t('EMAIL.CLICKED') }}</span>
                  <textarea
                    :value="currentEmail.clicked_body"
                    rows="3"
                    maxlength="6000"
                    :placeholder="t('EMAIL.CLICKED_PLACEHOLDER')"
                    @input="setClickedBody($event.target.value)"
                  />
                  <span class="block text-xs text-slate-500">
                    {{ t('EMAIL.CLICKED_HINT') }}
                  </span>
                </label>
                <div
                  v-if="showTestEmail"
                  class="flex flex-wrap items-center gap-2"
                >
                  <label class="flex items-center gap-2 text-sm">
                    <span class="whitespace-nowrap">{{
                      t('EMAIL.TEST_TO')
                    }}</span>
                    <input
                      v-model.trim="testTo"
                      type="email"
                      class="!mb-0 !w-64 h-8 text-sm"
                      :class="{ '!border-red-400': testToInvalid }"
                      :placeholder="t('EMAIL.TEST_TO_PLACEHOLDER')"
                    />
                  </label>
                  <woot-button
                    size="small"
                    variant="smooth"
                    icon="mail"
                    :is-loading="sendingTest"
                    :disabled="!currentEmail.body || testToInvalid"
                    @click="sendTestEmail"
                  >
                    {{ t('EMAIL.SEND_TEST') }}
                  </woot-button>
                  <span v-if="testToInvalid" class="text-xs text-red-600">
                    {{ t('EMAIL.TEST_TO_INVALID') }}
                  </span>
                </div>
                <p v-if="showTestEmail" class="m-0 text-xs text-slate-500">
                  {{ t('EMAIL.TEST_TO_HINT', { email: currentUserEmail }) }}
                </p>
              </template>
              <RepeatPlan
                v-if="isCommunicate"
                :count="(form.brief.repeats || []).length"
                :to.sync="form.brief.repeat_to"
                :is-email="isEmail"
                @add="addRepeat"
              />
            </template>

            <!-- Información completa (WhatsApp), a lo ancho -->
            <WhatsappFlow
              v-if="isWhatsapp && currentMessageTab === 'info'"
              :touches.sync="form.touches"
              :brief.sync="form.brief"
              :templates="inbox.templates"
              :attempts="attempts"
              :kind="kind"
              :event="event"
              :links="form.brief.links"
              part="info"
              :campaign-id="campaignId"
              :save="save"
            />

            <!-- Si contestó y se calla (todos los tipos) -->
            <section
              v-if="currentMessageTab === 'silent' && form.attend"
              class="flex flex-col gap-2 p-3 border rounded-md border-slate-100 dark:border-slate-700"
            >
              <p class="m-0 text-sm font-semibold">
                {{ t('OFFER_FLOW.SILENT_TITLE') }}
              </p>
              <p class="m-0 text-xs text-slate-500">
                {{ t('OFFER_FLOW.SILENT_HINT') }}
              </p>
              <FollowUpPlan
                :value="
                  (form.attend.settings || {}).follow_up || {
                    nudges: 2,
                    templates: [],
                  }
                "
                :templates="inboxTemplates"
                :quote="(form.attend.settings || {}).quote"
                kind="campaign_seller"
                @input="
                  form.attend = {
                    ...form.attend,
                    settings: { ...form.attend.settings, follow_up: $event },
                  }
                "
              />
              <!-- 2026-12-16: de dónde sale cada variable de sus plantillas (touches.template_vars, como el primer mensaje) -->
              <template v-if="isWhatsapp && silentTemplates.length">
                <p class="m-0 text-xs text-slate-500">
                  {{ t('OFFER_FLOW.SILENT_VARS_HINT') }}
                </p>
                <div
                  v-for="tpl in silentTemplates"
                  :key="tpl.name"
                  class="flex flex-col gap-1"
                >
                  <span class="text-xs font-medium text-slate-600">
                    {{ t('OFFER_FLOW.SILENT_VARS', { name: tpl.name }) }}
                  </span>
                  <TemplateVarRows
                    :template="tpl"
                    :rules="silentRules(tpl.name)"
                    :sources="silentSources"
                    :samples="silentSamples"
                    :guess="silentGuess"
                    @update:rules="setSilentRules(tpl.name, $event)"
                  />
                </div>
              </template>
            </section>
            <!-- Ofrecer y Reactivar con vigencia: el último aviso -->
            <LastCall
              v-if="currentMessageTab === 'last_call'"
              :brief.sync="form.brief"
              :is-whatsapp="isWhatsapp"
              :templates="inboxTemplates"
              :campaign-id="campaignId"
              :save="save"
            />
            <!-- Ofrecer y Reactivar con cita: el recordatorio de la cita -->
            <AppointmentReminder
              v-if="currentMessageTab === 'appointment'"
              :brief.sync="form.brief"
              :attend.sync="form.attend"
              :is-whatsapp="isWhatsapp"
              :templates="inboxTemplates"
              :campaign-id="campaignId"
              :save="save"
            />
            <!-- Invitar: recordatorios a los que confirmaron -->
            <EventReminders
              v-if="isInvite && currentMessageTab === 'reminders'"
              :brief.sync="form.brief"
              :is-whatsapp="isWhatsapp"
              :templates="inboxTemplates"
              :template-objects="inbox ? inbox.templates || [] : []"
              :event="event"
              :campaign-id="campaignId"
              :save="save"
            />
          </template>

          <!-- Cómo platica -->
          <CampaignTalk
            v-if="step === 'talk'"
            :brief.sync="form.brief"
            :attend.sync="form.attend"
            :kit="kit"
            :users="options.users"
            :teams="options.teams"
            :quick="quick"
            :inbox-ids="campaignInboxIds"
            @go="go"
          />

          <!-- Pruébalo y lanza -->
          <template v-if="step === 'review'">
            <LaunchPlan
              :form.sync="form"
              :sends="sends"
              :asked="asked"
              :checked="checks.length > 0 && !rechecking"
              :count="readyCount"
              :problem="scheduleProblem"
              :note="endsNote"
              :quick="quick"
              :is-email="isEmail"
              :continuous="continuous"
            >
              <LaunchChecklist
                :items="planItems"
                :step-of="fixStep"
                :step-names="stepLabels"
                :view-only="viewOnly"
                @go="goFix"
              />
              <p
                v-if="checkError"
                class="flex items-center gap-2 m-0 text-xs text-red-600"
              >
                <span>{{ checkErrorMessage }}</span>
                <button
                  type="button"
                  class="text-woot-600 hover:underline"
                  @click="saveAndCheck"
                >
                  {{ t('REVIEW.RETRY') }}
                </button>
              </p>
            </LaunchPlan>
          </template>
        </div>

        <!-- Derecha: cómo se ve y Probar -->
        <div
          v-if="showSide"
          class="flex flex-col min-h-0 gap-3 md:col-span-2 md:overflow-y-auto"
        >
          <p class="m-0 text-xs font-medium text-slate-600 dark:text-slate-300">
            {{ t('PREVIEW.TITLE') }}
          </p>
          <ConversationPreview
            v-if="isWhatsapp"
            :template="templateFor(1)"
            :rules="rulesFor(1)"
            :brief="previewBrief"
            :kind="kind"
            :event="event"
            :files="campaignFiles"
          />
          <EmailPreview
            v-else-if="isEmail"
            :subject="previewSubject"
            :preheader="form.brief.preheader || ''"
            :from="inbox ? inbox.name : ''"
            :blocks="previewEmail.blocks || []"
            :files="campaignFiles"
            :attached="richEmail ? previewEmail.files || [] : []"
            :image-text="previewEmail.image_text || 'below'"
            :signature="textSignature"
            :signature-html="signatureHtml"
            :brief="form.brief"
          />
          <p v-else class="m-0 text-xs text-slate-500">
            {{ t('PREVIEW.PICK_CHANNEL') }}
          </p>
          <CampaignChat
            v-if="showSideChat && step !== 'review'"
            :title="$t('READY_AGENTS.TEST.TITLE')"
            class="flex-1"
            :payload="chatPayload"
            :opener="opener"
            :disabled="!hasChannel"
          />
          <template v-if="step === 'review'">
            <div
              class="flex gap-1 p-1 rounded-md bg-slate-25 dark:bg-slate-800"
              role="tablist"
            >
              <button
                v-for="tab in testTabs"
                :key="tab"
                type="button"
                role="tab"
                :aria-selected="testTab === tab"
                class="flex-1 px-2 py-1 text-xs rounded"
                :class="
                  testTab === tab
                    ? 'bg-white dark:bg-slate-700 font-medium text-woot-700 dark:text-woot-300'
                    : 'text-slate-600 dark:text-slate-300'
                "
                @click="testTab = tab"
              >
                {{ t(`TEST_TABS.${tab}`) }}
              </button>
            </div>
            <CampaignCases
              v-if="testTab === 'cases'"
              :payload="chatPayload"
              :disabled="!hasChannel"
              :stored.sync="casesRun"
            />
            <!-- Invitar: simular y la prueba real, juntas en «Más pruebas» -->
            <template v-else-if="testTab === 'more'">
              <div class="flex gap-2 text-xs">
                <button
                  v-for="key in ['simulate', 'real']"
                  :key="key"
                  type="button"
                  class="px-2 py-1 border rounded-full"
                  :class="
                    moreTest === key
                      ? 'border-woot-500 text-woot-700'
                      : 'border-slate-200 text-slate-600 dark:border-slate-600 dark:text-slate-300'
                  "
                  data-view-ok
                  @click="moreTest = key"
                >
                  {{ t(`TEST_TABS.${key}`) }}
                </button>
              </div>
              <CampaignSimulator
                v-if="moreTest === 'simulate'"
                :is-communicate="isCommunicate"
                :campaign-id="campaignId"
                :save="save"
                :payload="chatPayload"
                :disabled="!hasChannel"
              />
              <CampaignTestRun
                v-else
                :is-communicate="isCommunicate"
                :campaign-id="campaignId"
                :save="save"
                :is-whatsapp="isWhatsapp"
                :disabled="!hasChannel"
              />
            </template>
            <CampaignChat
              v-else
              class="flex-1"
              :payload="chatPayload"
              :opener="opener"
              :disabled="!hasChannel"
            />
          </template>
        </div>
      </div>

      <div
        class="flex flex-wrap justify-end gap-2 pt-3 mt-2 border-t shrink-0 border-slate-100 dark:border-slate-700"
      >
        <woot-button
          v-if="!viewOnly"
          variant="clear"
          :is-loading="saving"
          @click="saveDraft"
        >
          {{ t('SAVE_DRAFT') }}
        </woot-button>
        <woot-button
          v-if="step !== steps[0]"
          variant="smooth"
          color-scheme="secondary"
          @click="back"
        >
          {{ $t('READY_AGENTS.BACK') }}
        </woot-button>
        <woot-button v-if="step !== 'review'" @click="next">
          {{ t('NEXT') }}
        </woot-button>
        <woot-button
          v-else-if="!viewOnly"
          icon="send"
          :is-loading="saving"
          :disabled="!!errors.length || !checks.length || !!scheduleProblem"
          :is-disabled="!!errors.length || !checks.length || !!scheduleProblem"
          @click="launch"
        >
          {{ form.start === 'later' ? t('SCHEDULE') : t('LAUNCH') }}
        </woot-button>
      </div>
    </template>
    <!-- Sin tipo (liga vieja o recarga): se elige antes de mostrar el asistente -->
    <woot-modal :show="showKindPicker" :on-close="leave">
      <woot-modal-header
        :header-title="t('CHOICE.KIND_TITLE')"
        :header-content="t('CHOICE.KIND_SUBTITLE')"
      />
      <div class="px-8 pb-6">
        <CampaignKindPicker @pick="pickKind" />
      </div>
    </woot-modal>
  </div>
</template>
