<!--
  Asistente de la función «Atención a prospectos» (Plan-Motor-Agentes §11.14.5): crear o cambiar
  un agente, paso a paso, sin tener que pensar, solo contestar:
    1 el agente y sus bandejas · 2 tu negocio · 3 qué sabe (sus fuentes) · 4 qué le preguntas ·
    5 cómo platica (dudas, lo que no encuentra, fuera de tema) · 6 cuándo califica y cuándo no ·
    7 qué hacer al calificar y a quién · 8 objeciones · 9 indicaciones · 10 pruébalo y guarda
  A la derecha, el chat de prueba con el motor 2.0 real: tú eres el cliente y ves qué contesta y
  qué hizo, sin guardar ni mandar nada. Al editar se puede saltar a cualquier paso y guardar.
  El agente queda en la lista de agentes. Emite `saved` con el agente.
-->
<script>
import closingPreview, { closingVarsText } from './closingPreview';
import ReplyWait from './ReplyWait.vue';
import AppointmentTypePicker from './AppointmentTypePicker.vue'; // Plan-Agenda-Citas
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import ReadyAgentsAPI from 'dashboard/api/readyAgents';
import AiAgentAttachmentsAPI from 'dashboard/api/aiAgentAttachments';
import AgentFiles from './AgentFiles.vue';
import SourceOrder, { addSource } from './SourceOrder.vue';
import WizardTabs from './WizardTabs.vue';
import SubTabs from './SubTabs.vue';
import AgentVoice from './AgentVoice.vue';
import AgentTone from './AgentTone.vue';
import InboxEscalation from './InboxEscalation.vue';
import ShareDemoButton from 'dashboard/components/agentDemos/ShareDemoButton.vue'; // liga de prueba para prospectos
import AgentBusiness from './AgentBusiness.vue';
import FollowUpPlan from './FollowUpPlan.vue';
import PriceQuote, { flowOf, settingsFor } from './PriceQuote.vue';
import ProspectAdvisor from './ProspectAdvisor.vue';
import ProspectInform from './ProspectInform.vue';
import QuoteFollow from './QuoteFollow.vue';
import TemplateEye from './TemplateEye.vue';
import UnitTypesAPI from 'dashboard/api/unitTypes';

const T = 'READY_AGENTS';
// Las preguntas para calificar: una sola lista, en orden, que se hacen tal cual. Un agente nuevo
// trae unas de ejemplo (se quitan o cambian). Los de antes traían armadas con casilla
// (`qualify`) y preguntas propias en texto (`questions`): se pasan a la lista.
const QUALIFY_KEYS = [
  'need',
  'when',
  'budget',
  'decides',
  'location',
  'quantity',
  'source',
];
const EXAMPLE_KEYS = ['need', 'when', 'budget'];
const MAX_QUESTIONS = 10;
// «Cómo platica»: opciones, no texto libre (Motor2::Functions::ProspectRules). La primera es la
// recomendada.
const RULES = {
  doubts: ['answer', 'defer'],
  not_found: ['advisor', 'silent'],
  off_topic: ['redirect', 'answer'],
  human: ['finish_first', 'now'],
};
// Solo aplican si contesta dudas (con «No contesta dudas» se ven en gris).
const NEEDS_DOUBTS = ['not_found', 'off_topic'];
// Valores de antes: «lo pasa a una persona» y «lo descarta» se quitaron.
const LEGACY = {
  not_found: { continue: 'advisor', handoff: 'advisor' },
  off_topic: { discard: 'redirect' },
};
const CONTACT_FIELDS = ['name', 'email', 'company', 'city'];
// 2026-12-08 (orden que pidió el usuario): después de «Tu empresa», «Qué le preguntas» (lo principal del agente);
// «Precios y cotización» (antes «Cotizaciones» y lo de precios de «Qué sabe») al último.
const STEPS = [
  'agent',
  'business',
  'questions',
  'knows',
  'talk',
  'qualify',
  'follow',
  'files',
  'prices',
];
// 2026-12-08: al crear, «modo rápido»: solo lo esencial (nombre y bandejas, qué le pregunta y a quién se lo pasa); lo
// demás queda con los valores recomendados y se abre con «Ver todos los ajustes».
const QUICK_STEPS = ['agent', 'questions', 'qualify'];
// Fuentes de soporte (foro, CONTPAQ): casi nunca sirven para atender prospectos; van aparte.
const SUPPORT_KINDS = ['discourse', 'contpaq_support'];
const blank = kind => ({
  kind,
  name: '',
  display_name: '',
  // 2026-12-10: todo agente listo nace apagado; se prende desde la lista o aquí.
  enabled: false,
  // Fuentes que marcó en «Qué sabe» (las predefinidas van siempre, no se marcan).
  sources: [],
  // Cuándo se manda cada imagen o archivo (AgentFiles).
  files: {},
  inbox_ids: [],
  settings: {
    objective: 'handoff',
    // Al calificar (2026-12-10): lo que hace (se pueden juntar) y, aparte, si lo pasa a una persona.
    qualify_actions: [],
    qualify_handoff: true,
    // Mensajes finales que manda el sistema (vacío: la IA se despide como antes).
    closing_message: '',
    handoff_message: '',
    discard_message: '',
    // [{ text }] en la pantalla; se manda como lista de textos (question_list).
    question_list: [],
    doubts: 'answer',
    not_found: 'advisor',
    off_topic: 'redirect',
    human: 'finish_first',
    // Bienvenida: va tal cual al inicio de su primera respuesta (motor2['welcome']).
    welcome: '',
    qualified_when: '',
    // Cuándo es «caliente» (si no, la regla de siempre: lo necesita este mes y tiene presupuesto o decide).
    hot_when: '',
    discard_when: '',
    tone: 'empresa', // 2026-12-09: parte de «Cómo habla tu empresa» (AgentTone)
    // «Cómo habla tu empresa» que cambió solo para este agente (AgentVoice).
    voice: {},
    voice_mode: 'company',
    instructions: '',
    handoff_user_id: '',
    handoff_team_id: '',
    client_user_id: '',
    client_team_id: '',
    only_prospects: true,
    // Plan-Agenda-Citas: con un tipo de cita, lo de abajo sale del tipo ('' = sus campos de siempre).
    appointment_type_id: '',
    appointment_offer: 'slots', // cómo ofrece la cita: slots | link | both (AppointmentTypePicker)
    // Citas: con quién (Google conectado), duración, tipo y lugar o liga.
    appointment_user_ids: [],
    appointment_minutes: '30',
    appointment_kind: 'llamada',
    appointment_location: '',
    // Citas de servicio: la cita dura lo de cada servicio del Catálogo (Motor2::Skills::AppointmentServices).
    appointment_services: false,
    // Tu negocio
    business_what: '',
    // ¿Dónde están tus productos y precios? catalog | google_sheet:<id> | canned | none | units (paso «Qué sabe»).
    price_source: '',
    // Plan-Venta-Unidades U2 — el Inventario además de otra fuente, qué tipos y «Cómo ofrece» (vacío = como siempre).
    units_too: false,
    unit_type_ids: [],
    offer_count: '',
    price_mode: '',
    photos_mode: '',
    no_match: '',
    business_who: '',
    business_coverage: '',
    business_why: '',
    business_practical: '',
    // Calificar, objeciones y datos antes de pasarlo
    objections: [],
    required_contact: [],
    // El paso al asesor (ProspectAdvisor): vacío = como siempre.
    contact_time: '',
    pass_when: '',
    after_handoff: '',
    canned_mode: '', // exact = manda las predefinidas tal cual
    // Atender sin calificar (ProspectInform): vacío = como siempre.
    attend_mode: '',
    offer_steps: '',
    farewell_message: '',
    // Si deja de contestar (Motor2::FollowUp): recordatorios en 24 h y plantillas después.
    follow_up: { nudges: 2, templates: [], template_days: 2 },
    // Recordatorio de la cita y «¿otro horario?» si no llegó (Motor2::AppointmentNotice).
    appointment_notice: { on: true, template: '' },
    // En cuántas horas hábiles le debe escribir el vendedor (0 = sin aviso).
    attend_hours: 1,
    reply_wait: 15, // segundos antes de contestar (Motor2.wait_for)
    // Cotizar (Motor2::Skills::Quote): off | draft | send.
    quote: { mode: 'off', follow_days: 3 },
  },
});

export default {
  name: 'ReadyAgentModal',
  components: {
    ShareDemoButton,
    AppointmentTypePicker,
    ReplyWait,
    AgentFiles,
    SourceOrder,
    FollowUpPlan,
    PriceQuote,
    ProspectAdvisor,
    ProspectInform,
    QuoteFollow,
    TemplateEye,
    AgentVoice,
    AgentTone,
    InboxEscalation,
    WizardTabs,
    SubTabs,
    AgentBusiness,
  },
  props: {
    show: { type: Boolean, default: false },
    kind: { type: String, default: 'prospects' },
    title: { type: String, default: '' },
    agent: { type: Object, default: null },
    inboxes: { type: Array, default: () => [] },
    // Bandejas que ya tienen otro agente listo prendido (no se pueden elegir).
    takenInboxIds: { type: Array, default: () => [] },
    // Personas con Google Calendar conectado (con quién se agenda la cita).
    calendarUsers: { type: Array, default: () => [] },
    // Las fuentes de la cuenta con qué hay en cada una (Motor2::SourceMap).
    sources: { type: Array, default: () => [] },
    // La bienvenida con la que nace un agente nuevo, según su negocio (Motor2::Welcome).
    welcomeDefault: { type: String, default: '' },
    // Los mensajes finales con los que nace un agente nuevo { qualified, handoff } (Motor2::Welcome::CLOSINGS).
    closingDefaults: { type: Object, default: () => ({}) },
  },
  emits: ['close', 'saved'],
  data() {
    return {
      form: blank(this.kind),
      saving: false,
      suggesting: false,
      subTab: 'when', // pestañas dentro de «Al calificar» (y «Seguimiento»)
      chat: [],
      // La memoria del cliente en el chat de prueba (respuestas, cita…): va y viene con el motor.
      chatState: {},
      draft: '',
      testing: false,
      step: 'agent',
      pendingFiles: [],
      // Tipos de unidad activos (módulo «Venta de unidades»); vacío = sin Inventario.
      unitTypes: [],
      quick: false,
    };
  },
  computed: {
    // {{contacto}} y {{agente}} para el texto de ayuda (con llaves literales).
    welcomeVars() {
      return { contact: '{{contacto}}', agent: '{{agente}}' };
    },
    // Cómo le llega la bienvenida a un cliente llamado Pedro (Motor2::Welcome hace lo mismo al mandarla).
    welcomePreview() {
      const text = (this.form.settings.welcome || '').trim();
      if (!text) return '';
      const agent = (this.form.display_name || '').trim() || 'el asistente';
      return text
        .replace(/\{\{\s*contacto\s*\}\}/gi, 'Pedro')
        .replace(/\{\{\s*agente\s*\}\}/gi, agent);
    },
    ...mapGetters({
      agents: 'agents/getAgents',
      teams: 'teams/getTeams',
      currentUserId: 'getCurrentUserID',
    }),
    // Lo que se marca en «Qué sabe»: las que sirven (con contenido y no de soporte) a la vista; las de soporte y las
    // vacías, aparte (si ya estaban marcadas, se quedan a la vista).
    mainSources() {
      return this.otherSources.filter(
        s =>
          this.form.sources.includes(s.key) ||
          (!s.empty && !SUPPORT_KINDS.includes(s.kind))
      );
    },
    supportSources() {
      return this.otherSources.filter(
        s =>
          !this.form.sources.includes(s.key) &&
          !s.empty &&
          SUPPORT_KINDS.includes(s.kind)
      );
    },
    emptySources() {
      return this.otherSources.filter(
        s => !this.form.sources.includes(s.key) && s.empty
      );
    },
    // Debajo del título: qué es el modo rápido o «todos los ajustes» (al crear).
    quickHeader() {
      if (this.agent) return this.t('MODAL_SUBTITLE');
      return `${this.t('MODAL_SUBTITLE')} ${
        this.quick ? this.t('QUICK.ON') : this.t('QUICK.OFF')
      }`;
    },
    // Sin nadie a quien pasarlo (persona o equipo) no se guarda: el prospecto calificado se quedaba sin dueño.
    hasHandoff() {
      return !!(
        this.form.settings.handoff_user_id || this.form.settings.handoff_team_id
      );
    },
    hasCatalog() {
      return this.sources.some(s => s.key === 'catalog');
    },
    // Las bandejas donde atiende (Seguimiento › Después de 24 h, por canal).
    selectedInboxes() {
      return this.inboxes
        .filter(i => this.form.inbox_ids.includes(i.id))
        .map(i => ({ id: i.id, name: i.name, channel_type: i.channel_type }));
    },
    // Las plantillas aprobadas de su primera bandeja de WhatsApp (para después de las 24 h).
    waTemplates() {
      const inbox = this.inboxes.find(
        i =>
          this.form.inbox_ids.includes(i.id) &&
          String(i.channel_type).includes('Whatsapp')
      );
      if (!inbox) return [];
      const list =
        this.$store.getters['inboxes/getWhatsAppTemplates'](inbox.id) || [];
      return [...new Set(list.map(item => item.name))];
    },
    // «Ver la unidad» (prueba de manejo, recorrido) solo con el Inventario de unidades.
    appointmentKinds() {
      const kinds = ['llamada', 'videollamada', 'visita', 'oficina'];
      return this.unitTypes.length ? [...kinds, 'unidad'] : kinds;
    },
    appointment() {
      return (this.form.settings.qualify_actions || []).includes('appointment');
    },
    // {{contacto}} … {{folio}} para el texto de ayuda de los mensajes finales (con llaves literales).
    closingVars() {
      return { vars: closingVarsText() };
    },
    // Con un tipo de cita y Agenda avanzada, los avisos al cliente los define el tipo (Motor2::AppointmentNotice).
    typeOwnsNotices() {
      // 2026-12-15: con tipo de cita, el tipo decide si y cuándo (Booking::Reminder), con o sin Agenda avanzada; la
      // plantilla para después de 24 h sigue siendo la del agente.
      return !!this.form.settings.appointment_type_id;
    },
    contactFields() {
      return CONTACT_FIELDS;
    },
    rules() {
      return RULES;
    },
    // Sin contestar dudas no busca en ninguna fuente: «Qué sabe» no aplica.
    answersDoubts() {
      return this.form.settings.doubts !== 'defer';
    },
    canAddQuestion() {
      return this.form.settings.question_list.length < MAX_QUESTIONS;
    },
    cannedSource() {
      return this.sources.find(s => s.key === 'canned_response');
    },
    // Las que se marcan (el Catálogo de productos va en «productos y precios»).
    otherSources() {
      return this.sources.filter(
        s => s.key !== 'canned_response' && s.kind !== 'catalog'
      );
    },
    // El Inventario de unidades como una fuente más de «Qué sabe» (2026-12-17: solo estaba en «Precios y cotización»).
    unitNames() {
      return this.unitTypes.map(u => u.plural_name).join(', ');
    },
    unitsAvailable() {
      return this.unitTypes.reduce((n, u) => n + (u.available_count || 0), 0);
    },
    unitsOn() {
      const { settings } = this.form;
      return (
        settings.price_source === 'units' ||
        (!!settings.units_too && settings.price_source !== 'none')
      );
    },
    // Fuentes que tenía y ya no existen (Motor2::SourceMap#missing).
    missingSources() {
      return (this.agent && this.agent.missing_sources) || [];
    },
    priceSourceGone() {
      return this.missingSources.includes(this.form.settings.price_source);
    },
    // ¿Dónde están tus productos y precios?: catálogo, cada hoja, predefinidas o no da precios.
    priceOptions() {
      const options = this.sources
        .filter(s => s.kind === 'catalog' || s.kind === 'google_sheet')
        .filter(s => !s.empty || s.key === this.form.settings.price_source)
        .map(s => ({
          value: s.key,
          label: s.name,
          about: s.about,
          faq: s.sheet_mode === 'faq',
        }));
      const units = this.unitTypes.length
        ? [
            {
              value: 'units',
              label: this.t('KNOWS.PRICES.units', {
                types: this.unitNames,
              }),
            },
          ]
        : [];
      return [
        ...options,
        ...units,
        { value: 'canned', label: this.t('KNOWS.PRICES.canned') },
        { value: 'none', label: this.t('KNOWS.PRICES.none') },
      ];
    },
    priceSheetFaq() {
      const picked = this.priceOptions.find(
        o => o.value === this.form.settings.price_source
      );
      return !!(picked && picked.faq);
    },
    steps() {
      return this.quick ? QUICK_STEPS : STEPS;
    },
    stepLabels() {
      return Object.fromEntries(STEPS.map(s => [s, this.t(`STEPS.${s}`)]));
    },
    stepIndex() {
      return this.steps.indexOf(this.step);
    },
    isLast() {
      return this.stepIndex === this.steps.length - 1;
    },
    // Paso 1 completo: nombre y al menos una bandeja.
    agentReady() {
      return !!(this.form.name.trim() && this.form.inbox_ids.length);
    },
    canSave() {
      if (
        this.appointment &&
        !this.form.settings.appointment_type_id &&
        !this.form.settings.appointment_user_ids.length
      )
        return false;
      if (!this.hasHandoff) return false;
      return this.form.name.trim() && this.form.inbox_ids.length;
    },
  },
  watch: {
    // Cada paso empieza arriba (se quedaba en la altura del paso anterior).
    step() {
      this.$nextTick(() => {
        if (this.$refs.stepForm) this.$refs.stepForm.scrollTop = 0;
      });
      if (this.quick && this.step === 'qualify') this.subTab = 'after';
    },
    show: {
      immediate: true,
      handler(open) {
        if (open) this.reset();
      },
    },
    // Al elegir «En mi Inventario de unidades» con las preguntas de ejemplo sin tocar, van las del tipo
    // (auto: qué buscas, presupuesto, contado o crédito, auto a cuenta).
    'form.settings.price_source'(value) {
      if (value !== 'units' || !this.unitTypes.length) return;
      const current = this.form.settings.question_list.map(q => q.text);
      const examples = this.exampleQuestions().map(q => q.text);
      const untouched =
        !current.length || current.join('|') === examples.join('|');
      const preset = this.unitTypes.find(u => u.preset)?.preset;
      const key = `${T}.KNOWS.UNITS.QUESTIONS.${preset}`;
      if (!untouched || !preset || !this.$te(key)) return;
      this.form.settings.question_list = this.$t(key)
        .split('|')
        .map(text => ({ text }));
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    reset() {
      const base = blank(this.kind);
      this.form = this.agent
        ? {
            ...base,
            ...JSON.parse(JSON.stringify(this.agent)),
            settings: {
              ...base.settings,
              ...JSON.parse(JSON.stringify(this.agent.settings || {})),
              question_list: this.questionsOf(this.agent.settings || {}),
              ...this.rulesOf(this.agent.settings || {}),
              price_source: this.priceSourceOf(this.agent.settings || {}),
              ...this.qualifyOf(this.agent.settings || {}),
              objections: this.agent.settings?.objections || [],
              required_contact: this.agent.settings?.required_contact || [],
              // Los agentes de antes no tenían recordatorios: siguen sin ellos hasta que los prendan.
              follow_up: {
                nudges: 0,
                templates: [],
                template_days: 2,
                ...(this.agent.settings?.follow_up || {}),
              },
              appointment_notice: {
                on: false,
                template: '',
                ...(this.agent.settings?.appointment_notice || {}),
              },
              attend_hours: this.agent.settings?.attend_hours ?? 0,
              quote: {
                mode: 'off',
                follow_days: 3,
                ...(this.agent.settings?.quote || {}),
              },
            },
          }
        : {
            ...base,
            settings: {
              ...base.settings,
              question_list: this.exampleQuestions(),
              price_source: this.priceSourceOf({}),
              welcome: this.welcomeDefault,
              closing_message: this.closingDefaults.qualified || '',
              handoff_message: this.closingDefaults.handoff || '',
              // Quien lo crea recibe a los calificados y a los clientes sin responsable (lo puede cambiar).
              handoff_user_id: this.currentUserId || '',
              client_user_id: this.currentUserId || '',
              // Nuevo: con Catálogo, borrador para el vendedor (recomendado).
              quote: {
                mode: this.hasCatalog ? 'draft' : 'off',
                follow_days: 3,
              },
            },
          };
      // Las que ya no existen no se vuelven a guardar.
      this.form.sources = this.form.sources.filter(
        key => !this.missingSources.includes(key)
      );
      // Precios y cotización: la elección de cómo maneja los precios, con lo que eso implica (PriceQuote).
      this.form.settings = settingsFor(
        { ...this.form.settings, price_flow: flowOf(this.form.settings) },
        this.form.settings.price_source === 'catalog' && this.hasCatalog
      );
      this.chat = [];
      this.chatState = {};
      this.draft = '';
      this.step = 'agent';
      this.quick = !this.agent;
      this.subTab = 'when';
      this.pendingFiles = [];
      this.$store.dispatch('agents/get');
      this.$store.dispatch('teams/get');
      this.loadUnitTypes();
    },
    // Con el módulo «Venta de unidades», sus tipos (para «En mi Inventario de unidades»).
    async loadUnitTypes() {
      const accountId = Number(this.$route.params.accountId);
      const on =
        this.kind === 'prospects' &&
        this.$store.getters['accounts/hasCapability'](
          accountId,
          'unit_inventory'
        );
      if (!on) {
        this.unitTypes = [];
        return;
      }
      try {
        const { data } = await UnitTypesAPI.list();
        this.unitTypes = data.unit_types.filter(u => u.active);
      } catch {
        this.unitTypes = [];
      }
    },
    go(step) {
      // Al crear, no se avanza sin nombre y bandeja; al editar se salta a cualquier paso.
      if (!this.agent && step !== 'agent' && !this.agentReady) return;
      this.step = step;
    },
    next() {
      if (!this.isLast) this.go(this.steps[this.stepIndex + 1]);
    },
    back() {
      if (this.stepIndex > 0) this.step = this.steps[this.stepIndex - 1];
    },
    // «Ver todos los ajustes» / «Volver al modo rápido» (solo al crear).
    toggleQuick() {
      this.quick = !this.quick;
      if (!this.steps.includes(this.step)) this.step = 'agent';
    },
    // «No encontró» y «fuera de tema» solo aplican si contesta dudas.
    ruleOff(rule) {
      return !this.answersDoubts && NEEDS_DOUBTS.includes(rule);
    },
    toggleSource(key) {
      const list = this.form.sources;
      this.form.sources = list.includes(key)
        ? list.filter(k => k !== key)
        : addSource(list, key);
    },
    // Con Catálogo o una hoja viva, el Inventario va además; si no, de ahí salen los productos y los precios.
    toggleUnits() {
      const { settings } = this.form;
      const sells = this.sources.some(
        s =>
          s.key === settings.price_source &&
          ['catalog', 'google_sheet'].includes(s.kind)
      );
      let changes = { price_source: 'units', units_too: false };
      if (this.unitsOn) {
        const hasCatalog = this.hasCatalog ? 'catalog' : 'canned';
        changes = {
          units_too: false,
          price_source:
            settings.price_source === 'units'
              ? hasCatalog
              : settings.price_source,
        };
      } else if (sells) {
        changes = { units_too: true };
      }
      const next = { ...settings, ...changes };
      this.form.settings = settingsFor(
        next,
        next.price_source === 'catalog' && this.hasCatalog
      );
    },
    resetChat() {
      this.chat = [];
      this.chatState = {};
    },
    // Las de ejemplo (agente nuevo) o las guardadas; en un agente de antes, sus armadas prendidas
    // y sus preguntas propias.
    questionsOf(settings) {
      const saved = settings.question_list;
      if (Array.isArray(saved) && saved.length)
        return saved.map(text => ({ text }));
      if (!Array.isArray(settings.qualify) || !settings.qualify.length)
        return settings.questions
          ? [{ text: this.t('QUALIFY.need.ASK') }, { text: settings.questions }]
          : this.exampleQuestions();
      const armed = QUALIFY_KEYS.filter(key =>
        settings.qualify.some(q => q.key === key && q.on)
      ).map(key => {
        const row = settings.qualify.find(q => q.key === key);
        return { text: row.text || this.t(`QUALIFY.${key}.ASK`) };
      });
      const own = settings.questions ? [{ text: settings.questions }] : [];
      return [...armed, ...own];
    },
    // Lo guardado; los de antes con «mis precios están en el Catálogo» → el catálogo; un agente
    // nuevo, el catálogo si la cuenta tiene, si no las predefinidas.
    priceSourceOf(settings) {
      if (settings.price_source) return settings.price_source;
      const hasCatalog = this.sources.some(s => s.kind === 'catalog');
      if (settings.business_use_catalog || (!this.agent && hasCatalog))
        return 'catalog';
      return 'canned';
    },
    // Las opciones guardadas; las de antes pasan a la recomendada.
    rulesOf(settings) {
      return Object.fromEntries(
        Object.entries(RULES).map(([rule, values]) => {
          const saved = settings[rule];
          const value = (LEGACY[rule] && LEGACY[rule][saved]) || saved;
          return [rule, values.includes(value) ? value : values[0]];
        })
      );
    },
    exampleQuestions() {
      return EXAMPLE_KEYS.map(key => ({ text: this.t(`QUALIFY.${key}.ASK`) }));
    },
    // Ideas comunes para descartar (fuera de zona, presupuesto, no lo vendemos…): se agregan al texto.
    addDiscardIdea(idea) {
      const now = this.form.settings.discard_when.trim();
      if (now.includes(idea)) return;
      this.form.settings.discard_when = now ? `${now}; ${idea}` : idea;
    },
    // Preguntas para calificar según su negocio (cualquier giro); quedan para que las cambie.
    async suggestQuestions() {
      this.suggesting = true;
      try {
        const { data } = await ReadyAgentsAPI.suggest(
          'questions',
          this.form.settings
        );
        if (data.questions?.length)
          this.form.settings.question_list = data.questions.map(text => ({
            text,
          }));
      } catch (e) {
        useAlert(this.t('QUESTIONS_LIST.SUGGEST_ERROR'));
      } finally {
        this.suggesting = false;
      }
    },
    addQuestion() {
      if (this.canAddQuestion)
        this.form.settings.question_list.push({ text: '' });
    },
    removeQuestion(index) {
      this.form.settings.question_list.splice(index, 1);
    },
    // ↑ / ↓: el agente las hace en el orden de la lista.
    moveQuestion(index, step) {
      const list = this.form.settings.question_list;
      const to = index + step;
      if (to < 0 || to >= list.length) return;
      list.splice(to, 0, list.splice(index, 1)[0]);
    },
    toggleCalendarUser(id) {
      const ids = this.form.settings.appointment_user_ids.map(String);
      const key = String(id);
      this.form.settings.appointment_user_ids = ids.includes(key)
        ? ids.filter(i => i !== key)
        : [...ids, key];
    },
    calendarUserOn(id) {
      return this.form.settings.appointment_user_ids
        .map(String)
        .includes(String(id));
    },
    toggleContact(field) {
      const list = this.form.settings.required_contact;
      this.form.settings.required_contact = list.includes(field)
        ? list.filter(f => f !== field)
        : [...list, field];
    },
    addObjection() {
      this.form.settings.objections.push({ objection: '', answer: '' });
    },
    removeObjection(index) {
      this.form.settings.objections.splice(index, 1);
    },
    toggleInbox(id) {
      const ids = this.form.inbox_ids;
      this.form.inbox_ids = ids.includes(id)
        ? ids.filter(i => i !== id)
        : [...ids, id];
    },
    // Los agentes de antes solo tenían «objective»: se leen igual que funcionaban (Motor2::Functions::ProspectQualify).
    qualifyOf(settings) {
      if (Array.isArray(settings.qualify_actions)) {
        return {
          qualify_actions: settings.qualify_actions,
          qualify_handoff: settings.qualify_handoff !== false,
        };
      }
      const objective = settings.objective || 'handoff';
      return {
        qualify_actions: ['opportunity', 'appointment'].includes(objective)
          ? [objective]
          : [],
        qualify_handoff: ['handoff', 'collect'].includes(objective),
      };
    },
    toggleAction(action) {
      const list = this.form.settings.qualify_actions || [];
      this.form.settings.qualify_actions = list.includes(action)
        ? list.filter(a => a !== action)
        : [...list, action];
    },
    // Cómo le llega a un cliente llamado Pedro (closingPreview.js).
    closingPreview(text) {
      return closingPreview(text, {
        agent: this.form.display_name || '',
        cita: this.appointment ? 'jueves 12 de diciembre a las 10:00' : '',
      });
    },
    payload() {
      const { settings } = this.form;
      const actions = settings.qualify_actions || [];
      // El «objective» de antes, para lo que todavía lo lee (Constructor, kits).
      let objective = settings.qualify_handoff ? 'handoff' : 'collect';
      if (actions.includes('opportunity')) objective = 'opportunity';
      if (actions.includes('appointment')) objective = 'appointment';
      return {
        ...this.form,
        name: this.form.name.trim(),
        settings: {
          ...settings,
          // Una sola lista: lo de antes (armadas con casilla y preguntas propias) se deja vacío.
          question_list: settings.question_list
            .map(q => q.text.trim())
            .filter(Boolean),
          objective,
          qualify: [],
          questions: '',
          objections: settings.objections.filter(
            o => o.objection.trim() && o.answer.trim()
          ),
        },
      };
    },
    // Agente nuevo: los archivos que eligió en «Imágenes y archivos» se suben ya que existe.
    async uploadPending(agentId) {
      if (this.agent || !this.pendingFiles.length) return;
      try {
        await Promise.all(
          this.pendingFiles.map(f => AiAgentAttachmentsAPI.upload(agentId, f))
        );
      } catch (e) {
        useAlert(e.response?.data?.message || this.t('FILES.UPLOAD_ERROR'));
      }
    },
    async save() {
      if (!this.canSave || this.saving) return;
      this.saving = true;
      try {
        const { data } = this.agent
          ? await ReadyAgentsAPI.update(this.agent.id, {
              ready_agent: this.payload(),
            })
          : await ReadyAgentsAPI.create({ ready_agent: this.payload() });
        await this.uploadPending(data.agent.id);
        this.$emit('saved', data.agent);
      } catch (e) {
        useAlert(e.response?.data?.error || this.t('SAVE_ERROR'));
      } finally {
        this.saving = false;
      }
    },
    // Chat de prueba: tú eres el cliente.
    async send() {
      const text = this.draft.trim();
      if (!text || this.testing) return;
      this.chat.push({ role: 'user', content: text });
      this.draft = '';
      this.testing = true;
      try {
        const { data } = await ReadyAgentsAPI.test(
          { ...this.payload(), name: this.form.name.trim() || 'Agente' },
          this.chat
            .filter(m => ['user', 'assistant'].includes(m.role))
            .map(({ role, content }) => ({ role, content })),
          { id: this.agent && this.agent.id, state: this.chatState }
        );
        this.chatState = data.state || this.chatState;
        this.chat.push({
          role: 'assistant',
          content: data.reply || this.t('TEST.NO_MESSAGE'),
          tools: data.tools || [],
          decision: data.decision,
          files: data.files || [],
          previews: data.previews || [],
          temperature: (data.state || {}).temperature,
        });
      } catch (e) {
        this.chat.push({
          role: 'error',
          content: e.response?.data?.error || this.t('TEST.ERROR'),
        });
      } finally {
        this.testing = false;
        this.$nextTick(() => {
          const box = this.$refs.chatBox;
          if (box) box.scrollTop = box.scrollHeight;
        });
      }
    },
    toolLine(tool) {
      const label = this.$te(`${T}.TOOLS.${tool.name}`)
        ? this.t(`TOOLS.${tool.name}`)
        : tool.name;
      const detail = Object.values(tool.args || {})
        .filter(Boolean)
        .join(' · ');
      const line = detail ? `${label}: ${detail}` : label;
      // Lo que el código no dejó hacer (p. ej. pasarlo antes de terminar las preguntas).
      return tool.ok === false ? `${line} ${this.t('TEST.NOT_DONE')}` : line;
    },
  },
};
</script>

<template>
  <woot-modal :show="show" size="large" :on-close="() => $emit('close')">
    <div class="flex flex-col h-[85vh] min-h-0">
      <!-- 2026-12-08: el botón de modo rápido va en el encabezado, a la derecha del título (no entre las pestañas). -->
      <div class="flex items-start justify-between gap-3 pr-14">
        <woot-modal-header
          class="flex-1 min-w-0"
          :header-title="
            agent
              ? t('EDIT_TITLE', { name: agent.name })
              : t('NEW_TITLE', { title })
          "
          :header-content="quickHeader"
        />
        <woot-button
          v-if="!agent"
          class="mt-8 shrink-0"
          size="small"
          variant="smooth"
          data-test="quick-mode"
          @click="toggleQuick"
        >
          {{ quick ? t('QUICK.SHOW_ALL') : t('QUICK.BACK') }}
        </woot-button>
      </div>
      <WizardTabs
        class="px-4 md:px-8"
        :steps="steps"
        :current="step"
        :labels="stepLabels"
        @go="go"
      />
      <div
        class="grid flex-1 min-h-0 grid-cols-1 gap-5 px-4 pb-4 overflow-y-auto md:px-8 md:grid-cols-2 md:grid-rows-1 md:overflow-hidden"
      >
        <!-- El asistente: un paso a la vez -->
        <form
          ref="stepForm"
          class="ready-form flex flex-col gap-2.5 overflow-y-auto !p-0 !pr-1 !self-stretch"
          @submit.prevent="isLast || agent ? save() : next()"
        >
          <!-- Los pasos: al editar se puede saltar a cualquiera -->
          <p class="m-0 text-xs text-slate-500">
            {{
              t(`STEP_HINTS.${quick && step === 'qualify' ? 'after' : step}`)
            }}
          </p>

          <!-- 1 · El agente y sus bandejas -->
          <template v-if="step === 'agent'">
            <div class="grid grid-cols-2 gap-3">
              <label class="block">
                <span class="field-label">{{ t('FIELDS.NAME') }}</span>
                <input
                  v-model="form.name"
                  type="text"
                  :placeholder="t('FIELDS.NAME_PLACEHOLDER')"
                />
              </label>
              <label class="block">
                <span class="field-label">{{ t('FIELDS.DISPLAY_NAME') }}</span>
                <input
                  v-model="form.display_name"
                  type="text"
                  maxlength="30"
                  :placeholder="t('FIELDS.DISPLAY_NAME_PLACEHOLDER')"
                />
              </label>
            </div>
            <AgentTone v-model="form.settings.tone" />
            <ReplyWait v-model="form.settings.reply_wait" />
            <div>
              <span class="field-label">{{ t('FIELDS.INBOXES') }}</span>
              <div class="flex flex-wrap gap-1.5">
                <button
                  v-for="inbox in inboxes"
                  :key="inbox.id"
                  type="button"
                  class="px-2.5 py-1 text-xs border rounded-full"
                  :disabled="takenInboxIds.includes(inbox.id)"
                  :title="
                    takenInboxIds.includes(inbox.id)
                      ? t('FIELDS.INBOX_TAKEN')
                      : ''
                  "
                  :class="
                    form.inbox_ids.includes(inbox.id)
                      ? 'border-woot-500 bg-woot-50 text-woot-700 dark:bg-woot-900/30 dark:text-woot-200'
                      : 'border-slate-200 text-slate-600 dark:border-slate-700 dark:text-slate-300 disabled:opacity-40'
                  "
                  @click="toggleInbox(inbox.id)"
                >
                  {{ inbox.name }}
                </button>
              </div>
            </div>
            <label
              class="flex items-center gap-2 text-sm font-medium text-slate-800 dark:text-slate-100"
            >
              <input v-model="form.enabled" type="checkbox" class="!m-0" />
              {{ t('FIELDS.ENABLED') }}
            </label>
          </template>

          <!-- Una fuente que ya no existe: al abrirlo y en «Qué sabe» -->
          <p
            v-if="
              missingSources.length &&
              !unitsOn &&
              ['agent', 'knows'].includes(step)
            "
            class="p-2 m-0 text-xs text-red-700 rounded-md bg-red-50 dark:bg-red-900/20 dark:text-red-200"
            data-test="missing-sources"
          >
            {{ t('KNOWS.MISSING') }}
          </p>
          <!-- 2 · Tu negocio -->
          <template v-if="step === 'business'">
            <AgentBusiness v-model="form.settings" />
            <AgentVoice v-model="form.settings" />
          </template>

          <!-- 3 · Qué sabe: sus fuentes y qué hay en cada una -->
          <template v-if="step === 'knows'">
            <p
              v-if="!answersDoubts"
              class="p-2 m-0 text-xs rounded-md bg-amber-50 text-amber-800 dark:bg-amber-900/30 dark:text-amber-200"
            >
              {{ t('KNOWS.NO_DOUBTS') }}
            </p>
            <div
              class="p-2 text-xs rounded-md bg-slate-25 dark:bg-slate-800 text-slate-600 dark:text-slate-300"
            >
              <span class="block font-medium">{{ t('KNOWS.CANNED') }}</span>
              <span v-if="cannedSource">{{ cannedSource.about }}</span>
              <span v-else class="text-amber-700">{{
                t('KNOWS.NO_CANNED')
              }}</span>
              <label
                v-if="cannedSource && answersDoubts"
                class="flex items-start gap-2 mt-2 cursor-pointer"
              >
                <input
                  type="checkbox"
                  class="!m-0 mt-0.5 shrink-0"
                  data-test="canned-exact"
                  :checked="form.settings.canned_mode === 'exact'"
                  @change="
                    form.settings.canned_mode = $event.target.checked
                      ? 'exact'
                      : ''
                  "
                />
                <span>
                  {{ t('KNOWS.CANNED_EXACT') }}
                  <span class="block text-slate-500">
                    {{ t('KNOWS.CANNED_EXACT_HINT') }}
                  </span>
                </span>
              </label>
            </div>
            <label
              v-if="unitTypes.length"
              class="flex items-start gap-2 p-2 border rounded-md cursor-pointer border-slate-100 dark:border-slate-700"
            >
              <input
                type="checkbox"
                class="!m-0 mt-0.5 shrink-0"
                :checked="unitsOn"
                :disabled="!answersDoubts"
                data-test="source-units"
                @change="toggleUnits"
              />
              <span class="text-sm">
                <span class="block font-medium">
                  {{ t('KNOWS.UNITS.SOURCE', { types: unitNames }) }}
                </span>
                <span
                  class="block text-xs"
                  :class="unitsAvailable ? 'text-slate-500' : 'text-amber-700'"
                >
                  {{
                    unitsAvailable
                      ? t('KNOWS.UNITS.SOURCE_ABOUT', { n: unitsAvailable })
                      : t('KNOWS.UNITS.SOURCE_EMPTY')
                  }}
                </span>
              </span>
            </label>
            <p
              v-if="!otherSources.length && !unitTypes.length"
              class="m-0 text-xs text-slate-500"
            >
              {{ t('KNOWS.NO_OTHERS') }}
            </p>
            <label
              v-for="src in mainSources"
              :key="src.key"
              class="flex items-start gap-2 p-2 border rounded-md cursor-pointer border-slate-100 dark:border-slate-700"
            >
              <input
                type="checkbox"
                class="!m-0 mt-0.5 shrink-0"
                :checked="form.sources.includes(src.key)"
                :disabled="!answersDoubts"
                @change="toggleSource(src.key)"
              />
              <span class="text-sm">
                <span class="block font-medium">{{ src.name }}</span>
                <span class="block text-xs text-slate-500">{{
                  src.about
                }}</span>
              </span>
            </label>
            <details
              v-for="group in [
                { key: 'SUPPORT', list: supportSources },
                { key: 'EMPTY', list: emptySources },
              ].filter(g => g.list.length)"
              :key="group.key"
              class="text-xs text-slate-600 dark:text-slate-300"
            >
              <summary class="cursor-pointer">
                {{ t(`KNOWS.GROUP_${group.key}`, { n: group.list.length }) }}
              </summary>
              <label
                v-for="src in group.list"
                :key="src.key"
                class="flex items-start gap-2 p-2 mt-1 border rounded-md cursor-pointer border-slate-100 dark:border-slate-700"
              >
                <input
                  type="checkbox"
                  class="!m-0 mt-0.5 shrink-0"
                  :checked="form.sources.includes(src.key)"
                  :disabled="!answersDoubts || group.key === 'EMPTY'"
                  @change="toggleSource(src.key)"
                />
                <span class="text-sm">
                  <span class="block font-medium">{{ src.name }}</span>
                  <span class="block text-xs text-slate-500">{{
                    src.about
                  }}</span>
                </span>
              </label>
            </details>
            <SourceOrder v-model="form.sources" :sources="sources" />
            <p class="m-0 text-xs text-slate-500">
              {{ t('KNOWS.WHERE_HINT') }}
            </p>
          </template>

          <!-- 4 · Qué le preguntas -->
          <template v-if="step === 'questions'">
            <ProspectInform v-model="form.settings" part="mode" />
            <template v-if="form.settings.attend_mode !== 'inform'">
              <div class="flex items-center gap-2">
                <woot-button
                  size="small"
                  variant="smooth"
                  icon="wand"
                  :is-loading="suggesting"
                  @click="suggestQuestions"
                >
                  {{ t('QUESTIONS_LIST.SUGGEST') }}
                </woot-button>
                <span class="text-xs text-slate-500">{{
                  t('QUESTIONS_LIST.SUGGEST_HINT')
                }}</span>
              </div>
              <div
                v-for="(q, i) in form.settings.question_list"
                :key="i"
                class="flex items-center gap-2"
              >
                <span class="w-5 text-xs text-right shrink-0 text-slate-500">{{
                  t('QUESTIONS_LIST.NUMBER', { n: i + 1 })
                }}</span>
                <input
                  v-model="q.text"
                  type="text"
                  maxlength="300"
                  class="flex-1 !mb-0 h-8 text-sm"
                  :placeholder="t('QUESTIONS_LIST.PLACEHOLDER')"
                />
                <button
                  type="button"
                  class="px-1 text-slate-400 hover:text-slate-700 disabled:opacity-30"
                  :title="t('QUESTIONS_LIST.UP')"
                  :disabled="i === 0"
                  @click="moveQuestion(i, -1)"
                >
                  <fluent-icon icon="chevron-up" size="14" />
                </button>
                <button
                  type="button"
                  class="px-1 text-slate-400 hover:text-slate-700 disabled:opacity-30"
                  :title="t('QUESTIONS_LIST.DOWN')"
                  :disabled="i === form.settings.question_list.length - 1"
                  @click="moveQuestion(i, 1)"
                >
                  <fluent-icon icon="chevron-down" size="14" />
                </button>
                <button
                  type="button"
                  class="px-1 text-slate-400 hover:text-red-600"
                  :title="t('QUESTIONS_LIST.REMOVE')"
                  @click="removeQuestion(i)"
                >
                  <fluent-icon icon="dismiss" size="14" />
                </button>
              </div>
              <p
                v-if="!form.settings.question_list.length"
                class="m-0 text-xs text-amber-700"
              >
                {{ t('QUESTIONS_LIST.EMPTY') }}
              </p>
              <button
                v-if="canAddQuestion"
                type="button"
                class="self-start text-xs text-woot-600 hover:underline"
                @click="addQuestion"
              >
                {{ t('QUESTIONS_LIST.ADD') }}
              </button>
              <p class="m-0 text-xs text-slate-500">
                {{ t('QUESTIONS_LIST.SMART') }}
              </p>
            </template>
          </template>

          <!-- 5 · Cómo platica: dudas, lo que no encuentra y lo que no es del negocio -->
          <template v-if="step === 'talk'">
            <label class="block">
              <span class="field-label">{{ t('TALK.WELCOME') }}</span>
              <textarea
                v-model="form.settings.welcome"
                rows="3"
                maxlength="1500"
                :placeholder="t('TALK.WELCOME_PLACEHOLDER')"
              />
              <span class="block mt-1 text-xs text-slate-500">{{
                t('TALK.WELCOME_HINT')
              }}</span>
              <span class="block mt-1 text-xs text-slate-500">{{
                t('TALK.WELCOME_VARS', welcomeVars)
              }}</span>
              <span
                v-if="welcomePreview"
                class="block mt-1 text-xs text-slate-600 dark:text-slate-300"
              >
                {{ t('TALK.WELCOME_PREVIEW', { text: welcomePreview }) }}
              </span>
            </label>
            <fieldset
              v-for="(values, rule) in rules"
              :key="rule"
              :disabled="ruleOff(rule)"
              class="flex flex-col gap-1 p-2 m-0 border rounded-md border-slate-100 dark:border-slate-700"
              :class="{ 'opacity-50': ruleOff(rule) }"
            >
              <legend
                class="px-1 text-xs font-medium text-slate-600 dark:text-slate-300"
              >
                {{ t(`TALK.${rule}.QUESTION`) }}
              </legend>
              <p v-if="ruleOff(rule)" class="m-0 text-xs text-slate-500">
                {{ t('TALK.ONLY_IF_ANSWERS') }}
              </p>
              <label
                v-for="(value, i) in values"
                :key="value"
                class="flex items-start gap-2 text-sm cursor-pointer text-slate-700 dark:text-slate-200"
              >
                <input
                  v-model="form.settings[rule]"
                  type="radio"
                  class="!m-0 mt-1 shrink-0"
                  :value="value"
                />
                <span>
                  {{ t(`TALK.${rule}.${value}`) }}
                  <span v-if="i === 0" class="text-xs text-woot-600">{{
                    t('TALK.RECOMMENDED')
                  }}</span>
                </span>
              </label>
            </fieldset>
            <ProspectInform v-model="form.settings" part="farewell" />
          </template>

          <!-- 6 · Cuándo califica y cuándo no -->
          <SubTabs
            v-if="step === 'qualify' && !quick"
            v-model="subTab"
            :tabs="[
              { key: 'when', label: t('SUBTABS.WHEN') },
              { key: 'after', label: t('SUBTABS.AFTER') },
              { key: 'objections', label: t('SUBTABS.OBJECTIONS') },
            ]"
          />
          <template v-if="step === 'qualify' && subTab === 'when'">
            <label class="block">
              <span class="field-label">{{ t('FIELDS.QUALIFIED_WHEN') }}</span>
              <textarea
                v-model="form.settings.qualified_when"
                rows="3"
                :placeholder="t('FIELDS.QUALIFIED_PLACEHOLDER')"
              />
            </label>
            <label class="block">
              <span class="field-label">{{ t('FIELDS.DISCARD_WHEN') }}</span>
              <textarea
                v-model="form.settings.discard_when"
                rows="3"
                :placeholder="t('FIELDS.DISCARD_PLACEHOLDER')"
              />
            </label>
            <div class="flex flex-wrap gap-1.5">
              <button
                v-for="(idea, i) in t('FIELDS.DISCARD_IDEAS').split('|')"
                :key="i"
                type="button"
                class="px-2.5 py-1 text-xs border rounded-full border-slate-200 text-slate-600 dark:border-slate-700 dark:text-slate-300"
                @click="addDiscardIdea(idea)"
              >
                + {{ idea }}
              </button>
            </div>
            <label class="block">
              <span class="field-label">{{ t('FIELDS.HOT_WHEN') }}</span>
              <textarea
                v-model="form.settings.hot_when"
                rows="2"
                :placeholder="t('FIELDS.HOT_PLACEHOLDER')"
              />
            </label>
            <p class="m-0 text-xs text-slate-500">
              {{ t('SECTIONS.TEMPERATURE_HINT') }}
            </p>
          </template>

          <!-- 7 · Qué hacer al calificar y a quién -->
          <!-- Precios y cotización: de dónde salen, cómo los da y la cotización (Motor2::Functions::ProspectPriceFlow) -->
          <template v-if="step === 'prices'">
            <p
              v-if="priceSourceGone"
              class="p-2 m-0 text-xs text-red-700 rounded-md bg-red-50 dark:bg-red-900/20 dark:text-red-200"
              data-test="price-source-gone"
            >
              {{ t('KNOWS.MISSING_PRICES') }}
            </p>
            <PriceQuote
              v-model="form.settings"
              :price-options="priceOptions"
              :unit-types="unitTypes"
              :has-catalog="hasCatalog"
              :disabled="!answersDoubts"
              :sheet-faq="priceSheetFaq"
              @goFollow="go('follow')"
            />
            <ProspectInform v-model="form.settings" part="offers" />
          </template>

          <!-- Seguimiento: si deja de contestar (Motor2::FollowUp), con su línea de tiempo -->
          <!-- Seguimiento por etapa (2026-12-08): solo corre el de la etapa en que está el cliente; al avanzar, el anterior
               se detiene (Motor2::FollowUp, QuoteFollowUpJob, AppointmentNotice, AttendClock). -->
          <template v-if="step === 'follow'">
            <p
              class="p-2 m-0 text-xs rounded-md bg-woot-25 text-woot-800 dark:bg-woot-900/30 dark:text-woot-100"
            >
              {{ t('FOLLOW_STAGES.NOTE') }}
            </p>
            <section class="flex flex-col gap-2" data-test="follow-stage-chat">
              <h4 class="m-0 text-sm font-semibold">
                {{ t('FOLLOW_STAGES.CHAT') }}
              </h4>
              <FollowUpPlan
                v-model="form.settings.follow_up"
                :templates="waTemplates"
                :quote="form.settings.quote"
                :inboxes="selectedInboxes"
                kind="prospects"
              />
            </section>
            <section class="flex flex-col gap-2" data-test="follow-stage-quote">
              <h4 class="m-0 text-sm font-semibold">
                {{ t('FOLLOW_STAGES.QUOTE') }}
              </h4>
              <QuoteFollow
                v-if="form.settings.quote && form.settings.quote.mode !== 'off'"
                v-model="form.settings.quote"
                :templates="waTemplates"
              />
              <p v-else class="m-0 text-xs text-slate-500">
                {{ t('FOLLOW_STAGES.QUOTE_OFF') }}
                <button
                  type="button"
                  class="font-medium text-woot-600 hover:underline"
                  @click="go('prices')"
                >
                  {{ t('FOLLOW_STAGES.GO_PRICES') }}
                </button>
              </p>
            </section>
            <section
              class="flex flex-col gap-2"
              data-test="follow-stage-appointment"
            >
              <h4 class="m-0 text-sm font-semibold">
                {{ t('FOLLOW_STAGES.APPOINTMENT') }}
              </h4>
              <!-- Un solo dueño (2026-12-09): con un tipo de cita (Agenda avanzada) los avisos son del tipo -->
              <p
                v-if="appointment && typeOwnsNotices"
                class="m-0 text-xs text-slate-600 dark:text-slate-300"
                data-test="appointment-notice-by-type"
              >
                {{ t('FIELDS.APPOINTMENT_NOTICE_BY_TYPE') }}
              </p>
              <template v-if="appointment">
                <label
                  v-if="!typeOwnsNotices"
                  class="flex items-start gap-2 text-sm"
                >
                  <input
                    v-model="form.settings.appointment_notice.on"
                    type="checkbox"
                    class="!m-0 mt-1"
                  />
                  {{ t('FIELDS.APPOINTMENT_NOTICE') }}
                </label>
                <label
                  v-if="
                    (typeOwnsNotices || form.settings.appointment_notice.on) &&
                    waTemplates.length
                  "
                  class="block"
                >
                  <span class="field-label">{{
                    t('FIELDS.APPOINTMENT_NOTICE_TEMPLATE')
                  }}</span>
                  <span class="flex items-center gap-2">
                    <select
                      v-model="form.settings.appointment_notice.template"
                      class="!mb-0"
                    >
                      <option value="">{{ t('FIELDS.NO_TEMPLATE') }}</option>
                      <option
                        v-for="tpl in waTemplates"
                        :key="tpl"
                        :value="tpl"
                      >
                        {{ tpl }}
                      </option>
                    </select>
                    <TemplateEye
                      v-if="form.settings.appointment_notice.template"
                      :key="form.settings.appointment_notice.template"
                      :name="form.settings.appointment_notice.template"
                    />
                  </span>
                </label>
              </template>
              <p v-else class="m-0 text-xs text-slate-500">
                {{ t('FOLLOW_STAGES.APPOINTMENT_OFF') }}
              </p>
            </section>
            <section
              class="flex flex-col gap-2"
              data-test="follow-stage-seller"
            >
              <h4 class="m-0 text-sm font-semibold">
                {{ t('FOLLOW_STAGES.SELLER') }}
              </h4>
              <InboxEscalation :inbox-ids="form.inbox_ids" />
            </section>
          </template>

          <template v-if="step === 'qualify' && subTab === 'after'">
            <!-- Al calificar (2026-12-10): 1) qué hace, 2) si lo pasa a una persona, 3) mensajes finales -->
            <span class="field-label !mb-0">{{ t('AT_QUALIFY.ACTIONS') }}</span>
            <div class="flex flex-col gap-1" data-test="qualify-actions">
              <label
                v-for="action in ['opportunity', 'appointment']"
                :key="action"
                class="flex items-center gap-2 text-sm text-slate-700 dark:text-slate-200"
              >
                <input
                  type="checkbox"
                  class="!m-0"
                  :checked="form.settings.qualify_actions.includes(action)"
                  @change="toggleAction(action)"
                />
                {{ t(`AT_QUALIFY.ACTION.${action}`) }}
              </label>
              <p class="m-0 text-xs text-slate-500">
                {{ t('AT_QUALIFY.ACTIONS_HINT') }}
              </p>
            </div>
            <!-- Citas: con quién, duración, tipo y lugar -->
            <div
              v-if="appointment"
              class="flex flex-col gap-2 p-3 rounded-lg bg-slate-25 dark:bg-slate-800"
            >
              <!-- Plan-Agenda-Citas: el tipo de cita de la cuenta (vacío = los campos de abajo) -->
              <AppointmentTypePicker
                v-model="form.settings.appointment_type_id"
                :offer.sync="form.settings.appointment_offer"
              />
              <!-- Sin tipo de cita: con quién, duración, tipo, lugar y servicios. Con tipo, todo sale del tipo (no se repite). -->
              <template v-if="!form.settings.appointment_type_id">
                <span class="field-label !mb-0">{{
                  t('FIELDS.APPOINTMENT_USERS')
                }}</span>
                <p
                  v-if="!calendarUsers.length"
                  class="m-0 text-xs text-amber-700"
                >
                  {{ t('FIELDS.NO_CALENDARS') }}
                </p>
                <div v-else class="flex flex-wrap gap-1.5">
                  <button
                    v-for="u in calendarUsers"
                    :key="u.id"
                    type="button"
                    class="px-2.5 py-1 text-xs border rounded-full"
                    :class="
                      calendarUserOn(u.id)
                        ? 'border-woot-500 bg-woot-50 text-woot-700 dark:bg-woot-900/30 dark:text-woot-200'
                        : 'border-slate-200 text-slate-600 dark:border-slate-700 dark:text-slate-300'
                    "
                    @click="toggleCalendarUser(u.id)"
                  >
                    {{ u.name }}
                  </button>
                </div>
                <div class="grid grid-cols-3 gap-3">
                  <label class="block">
                    <span class="field-label">{{
                      t('FIELDS.APPOINTMENT_MINUTES')
                    }}</span>
                    <select v-model="form.settings.appointment_minutes">
                      <option
                        v-for="m in ['15', '30', '45', '60', '90']"
                        :key="m"
                        :value="m"
                      >
                        {{ t('FIELDS.MINUTES', { n: m }) }}
                      </option>
                    </select>
                  </label>
                  <label class="block">
                    <span class="field-label">{{
                      t('FIELDS.APPOINTMENT_KIND')
                    }}</span>
                    <select v-model="form.settings.appointment_kind">
                      <option v-for="k in appointmentKinds" :key="k" :value="k">
                        {{ t(`APPOINTMENT_KINDS.${k}`) }}
                      </option>
                    </select>
                  </label>
                  <label class="block">
                    <span class="field-label">{{
                      t('FIELDS.APPOINTMENT_LOCATION')
                    }}</span>
                    <input
                      v-model="form.settings.appointment_location"
                      type="text"
                      :placeholder="
                        t('FIELDS.APPOINTMENT_LOCATION_PLACEHOLDER')
                      "
                    />
                  </label>
                </div>
                <p class="m-0 text-xs text-slate-500">
                  {{ t('FIELDS.APPOINTMENT_HINT') }}
                </p>
                <label class="flex items-start gap-2 text-sm">
                  <input
                    v-model="form.settings.appointment_services"
                    type="checkbox"
                    class="!m-0 mt-1"
                  />
                  <span>
                    {{ t('FIELDS.APPOINTMENT_SERVICES') }}
                    <span class="block text-xs text-slate-500">
                      {{ t('FIELDS.APPOINTMENT_SERVICES_HINT') }}
                    </span>
                  </span>
                </label>
              </template>
            </div>
            <span class="field-label !mb-0">{{ t('AT_QUALIFY.HANDOFF') }}</span>
            <div class="flex flex-col gap-1" data-test="qualify-handoff">
              <label
                v-for="option in [true, false]"
                :key="String(option)"
                class="flex items-center gap-2 text-sm text-slate-700 dark:text-slate-200"
              >
                <input
                  v-model="form.settings.qualify_handoff"
                  type="radio"
                  class="!m-0"
                  :value="option"
                />
                {{
                  t(option ? 'AT_QUALIFY.HANDOFF_YES' : 'AT_QUALIFY.HANDOFF_NO')
                }}
              </label>
              <p class="m-0 text-xs text-slate-500">
                {{ t('AT_QUALIFY.HANDOFF_HINT') }}
              </p>
            </div>
            <div class="grid grid-cols-2 gap-3">
              <label class="block">
                <span class="field-label">{{ t('FIELDS.HANDOFF_USER') }}</span>
                <select v-model="form.settings.handoff_user_id">
                  <option value="">{{ t('FIELDS.CHOOSE_PERSON') }}</option>
                  <option v-for="a in agents" :key="a.id" :value="a.id">
                    {{ a.name }}
                  </option>
                </select>
              </label>
              <label class="block">
                <span class="field-label">{{ t('FIELDS.HANDOFF_TEAM') }}</span>
                <select v-model="form.settings.handoff_team_id">
                  <option value="">{{ t('FIELDS.NO_TEAM') }}</option>
                  <option v-for="team in teams" :key="team.id" :value="team.id">
                    {{ team.name }}
                  </option>
                </select>
              </label>
            </div>
            <p
              v-if="!hasHandoff"
              class="p-2 m-0 text-xs rounded-md bg-red-50 text-red-700 dark:bg-red-900/30 dark:text-red-200"
              data-test="handoff-required"
            >
              {{ t('FIELDS.HANDOFF_REQUIRED') }}
            </p>
            <ProspectAdvisor v-model="form.settings" part="pass" />
            <fieldset
              class="flex flex-col gap-2 p-3 border rounded-lg border-slate-100 dark:border-slate-700"
              data-test="closing-messages"
            >
              <legend class="px-1 text-sm font-semibold">
                {{ t('AT_QUALIFY.CLOSINGS') }}
              </legend>
              <p class="m-0 text-xs text-slate-500">
                {{ t('AT_QUALIFY.CLOSINGS_HINT', closingVars) }}
              </p>
              <label
                v-for="field in [
                  'closing_message',
                  'handoff_message',
                  'discard_message',
                ]"
                :key="field"
                class="block"
              >
                <span class="field-label">{{ t(`AT_QUALIFY.${field}`) }}</span>
                <textarea
                  v-model="form.settings[field]"
                  rows="2"
                  maxlength="500"
                  :placeholder="t('AT_QUALIFY.EMPTY_PLACEHOLDER')"
                />
                <span
                  v-if="closingPreview(form.settings[field])"
                  class="block mt-1 text-xs text-slate-600 dark:text-slate-300"
                >
                  {{
                    t('TALK.WELCOME_PREVIEW', {
                      text: closingPreview(form.settings[field]),
                    })
                  }}
                </span>
              </label>
            </fieldset>
            <span class="field-label">{{ t('FIELDS.REQUIRED_CONTACT') }}</span>
            <div class="flex flex-wrap gap-1.5">
              <button
                v-for="field in contactFields"
                :key="field"
                type="button"
                class="px-2.5 py-1 text-xs border rounded-full"
                :class="
                  form.settings.required_contact.includes(field)
                    ? 'border-woot-500 bg-woot-50 text-woot-700 dark:bg-woot-900/30 dark:text-woot-200'
                    : 'border-slate-200 text-slate-600 dark:border-slate-700 dark:text-slate-300'
                "
                @click="toggleContact(field)"
              >
                {{ t(`CONTACT_FIELDS.${field}`) }}
              </button>
            </div>
            <ProspectAdvisor v-model="form.settings" part="contact" />
            <label
              class="flex items-center gap-2 text-sm text-slate-700 dark:text-slate-200"
            >
              <input
                v-model="form.settings.only_prospects"
                type="checkbox"
                class="!m-0"
              />
              {{ t('FIELDS.ONLY_PROSPECTS') }}
            </label>
            <div
              v-if="form.settings.only_prospects"
              class="grid grid-cols-2 gap-3"
            >
              <label class="block">
                <span class="field-label">{{ t('FIELDS.CLIENT_USER') }}</span>
                <select v-model="form.settings.client_user_id">
                  <option value="">{{ t('FIELDS.NOBODY') }}</option>
                  <option v-for="a in agents" :key="a.id" :value="a.id">
                    {{ a.name }}
                  </option>
                </select>
              </label>
              <label class="block">
                <span class="field-label">{{ t('FIELDS.CLIENT_TEAM') }}</span>
                <select v-model="form.settings.client_team_id">
                  <option value="">{{ t('FIELDS.NO_TEAM') }}</option>
                  <option v-for="team in teams" :key="team.id" :value="team.id">
                    {{ team.name }}
                  </option>
                </select>
              </label>
            </div>
          </template>

          <!-- 8 · Objeciones -->
          <template v-if="step === 'qualify' && subTab === 'objections'">
            <div
              v-for="(o, i) in form.settings.objections"
              :key="i"
              class="flex flex-col gap-1 p-2 rounded-md bg-slate-25 dark:bg-slate-800"
            >
              <div class="flex items-center gap-2">
                <input
                  v-model="o.objection"
                  type="text"
                  class="flex-1 !mb-0 h-8 text-sm"
                  :placeholder="t('OBJECTIONS.OBJECTION_PLACEHOLDER')"
                />
                <button
                  type="button"
                  class="px-1 text-slate-400 hover:text-red-600"
                  :title="t('OBJECTIONS.REMOVE')"
                  @click="removeObjection(i)"
                >
                  <fluent-icon icon="dismiss" size="14" />
                </button>
              </div>
              <textarea
                v-model="o.answer"
                rows="2"
                class="!mb-0 text-sm"
                :placeholder="t('OBJECTIONS.ANSWER_PLACEHOLDER')"
              />
            </div>
            <button
              type="button"
              class="self-start text-xs text-woot-600 hover:underline"
              @click="addObjection"
            >
              {{ t('OBJECTIONS.ADD') }}
            </button>
          </template>

          <!-- 9 · Indicaciones -->
          <template v-if="step === 'files'">
            <AgentFiles
              v-model="form.files"
              kind="prospects"
              :agent-id="agent ? agent.id : null"
              :booking="appointment"
              @pending="pendingFiles = $event"
            />
          </template>

          <template v-if="step === 'talk'">
            <label class="block">
              <span class="field-label">{{ t('FIELDS.INSTRUCTIONS') }}</span>
              <textarea
                v-model="form.settings.instructions"
                rows="6"
                :placeholder="t('FIELDS.INSTRUCTIONS_PLACEHOLDER')"
              />
            </label>
          </template>

          <!-- 10 · Pruébalo y guarda -->
          <template v-if="isLast">
            <p class="m-0 text-sm text-slate-700 dark:text-slate-200">
              {{ t('STEP_TEST.READY', { name: form.name.trim() || '—' }) }}
            </p>
            <p
              v-if="!form.enabled"
              class="m-0 text-xs text-amber-700 dark:text-amber-400"
            >
              {{ t('STEP_TEST.OFF') }}
            </p>
          </template>
        </form>

        <!-- Chat de prueba: tú eres el cliente -->
        <div
          class="flex flex-col min-h-[22rem] border rounded-lg md:min-h-0 border-slate-100 dark:border-slate-700"
        >
          <div
            class="flex items-center justify-between px-3 py-2 border-b border-slate-100 dark:border-slate-700"
          >
            <span
              class="text-sm font-medium text-slate-800 dark:text-slate-100"
              >{{ t('TEST.TITLE') }}</span
            >
            <ShareDemoButton
              :agent-id="agent ? agent.id : null"
              :agent-name="agent ? agent.name : ''"
              class="ml-auto mr-2"
            />
            <button
              type="button"
              class="text-xs text-woot-600 hover:underline"
              @click="chat = []"
            >
              {{ t('TEST.RESET') }}
            </button>
          </div>
          <div
            ref="chatBox"
            class="flex-1 min-h-0 p-3 space-y-2 overflow-y-auto"
          >
            <p v-if="!chat.length" class="m-0 text-xs text-slate-500">
              {{ t('TEST.HINT') }}
            </p>
            <div
              v-for="(m, i) in chat"
              :key="i"
              class="flex"
              :class="m.role === 'user' ? 'justify-start' : 'justify-end'"
            >
              <div
                class="max-w-[85%] px-3 py-2 text-sm rounded-lg whitespace-pre-line"
                :class="{
                  'bg-slate-100 text-slate-800 dark:bg-slate-800 dark:text-slate-100':
                    m.role === 'user',
                  'bg-woot-50 text-slate-800 dark:bg-woot-900/30 dark:text-slate-100':
                    m.role === 'assistant',
                  'bg-red-50 text-red-700': m.role === 'error',
                }"
              >
                <span>{{ m.content }}</span>
                <span
                  v-for="(tool, j) in m.tools || []"
                  :key="j"
                  class="block mt-1 text-[11px] text-slate-500"
                >
                  {{ t('TEST.TOOL', { tool: toolLine(tool) }) }}
                </span>
                <span
                  v-if="(m.files || []).length"
                  class="block mt-1 text-[11px] text-slate-500"
                >
                  {{ t('TEST.FILES', { files: m.files.join(', ') }) }}
                </span>
                <!-- Lo que mandaría: la miniatura de la imagen o la liga del archivo. -->
                <span
                  v-if="(m.previews || []).length"
                  class="flex flex-wrap gap-2 mt-1"
                >
                  <a
                    v-for="file in m.previews"
                    :key="file.url"
                    :href="file.url"
                    target="_blank"
                    rel="noopener noreferrer"
                    class="text-[11px] text-woot-600 hover:underline"
                  >
                    <img
                      v-if="file.image"
                      :src="file.url"
                      :alt="file.name"
                      class="object-cover w-32 h-32 border rounded-md border-slate-100 dark:border-slate-700"
                    />
                    <span v-else>{{ file.name }}</span>
                  </a>
                </span>
                <span
                  v-if="m.decision"
                  class="block mt-1 text-[11px] font-medium text-woot-700"
                >
                  {{
                    t('TEST.DECISION', {
                      decision: t(`DECISIONS.${m.decision[0]}`),
                    })
                  }}
                  {{
                    m.temperature
                      ? ` · ${t(`TEMPERATURES.${m.temperature}`)}`
                      : ''
                  }}
                </span>
              </div>
            </div>
            <p v-if="testing" class="m-0 text-xs text-right text-slate-400">
              {{ t('TEST.TYPING') }}
            </p>
          </div>
          <form
            class="flex gap-2 !p-2 !self-stretch border-t border-slate-100 dark:border-slate-700"
            @submit.prevent="send"
          >
            <input
              v-model="draft"
              type="text"
              class="flex-1 !mb-0 h-9 text-sm"
              :placeholder="t('TEST.PLACEHOLDER')"
            />
            <woot-button
              size="small"
              :is-loading="testing"
              :disabled="!draft.trim()"
            >
              {{ t('TEST.SEND') }}
            </woot-button>
          </form>
        </div>
      </div>
      <div class="flex items-center justify-end gap-2 px-8 pb-6">
        <button
          v-if="!hasHandoff && form.name.trim()"
          type="button"
          class="mr-auto text-xs text-left text-red-600 hover:underline"
          @click="go('qualify')"
        >
          {{ t('FIELDS.HANDOFF_MISSING') }}
        </button>
        <woot-button variant="clear" type="button" @click="$emit('close')">
          {{ t('CANCEL') }}
        </woot-button>
        <woot-button
          v-if="stepIndex > 0"
          variant="smooth"
          color-scheme="secondary"
          type="button"
          @click="back"
        >
          {{ t('BACK') }}
        </woot-button>
        <woot-button
          v-if="!isLast"
          :variant="agent ? 'smooth' : 'solid'"
          :disabled="!agent && !agentReady"
          type="button"
          @click="next"
        >
          {{ t('NEXT') }}
        </woot-button>
        <woot-button :is-loading="saving" :disabled="!canSave" @click="save">
          {{ t('SAVE') }}
        </woot-button>
      </div>
    </div>
  </woot-modal>
</template>

<style lang="scss" scoped>
// Formulario compacto (como el de tareas): etiquetas chicas y campos de 36 px.
.ready-form {
  .field-label {
    @apply block mb-1 text-xs font-medium text-slate-600 dark:text-slate-300;
  }

  input[type='text'] {
    @apply h-9 py-1 px-2 mb-0 text-sm;
  }

  select {
    @apply h-9 py-1 pl-2 pr-8 mb-0 text-sm;
  }

  textarea {
    @apply mb-0 text-sm;
  }
}
</style>
