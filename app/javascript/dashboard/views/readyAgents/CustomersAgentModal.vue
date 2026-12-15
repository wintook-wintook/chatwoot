<!--
  Asistente de la función «Atención a clientes» (Plan-Motor-Agentes §11.15.3): crear o cambiar un
  agente, paso a paso:
    1 el agente y sus bandejas · 2 tu negocio · 3 qué atiende (áreas: Soporte, Comercial,
    Administrativo y «Otra», con ejemplos sí/no, qué hace y a quién se pasa) · 4 qué sabe ·
    5 cómo platica · 6 indicaciones · 7 pruébalo («Probar la matriz» + chat de prueba)
  Con el taller activo, «Qué atiende» trae la pestaña «Taller» (antes de «Otra»): como las demás áreas (ejemplos,
  a quién se pasa, reglas y horario) más cómo va su equipo, agendar su entrada, kilometraje, garantía y para
  recoger (Motor2::Functions::CustomerWorkshop; se guarda en settings.workshop).
  Qué área toca en cada mensaje lo decide el clasificador del código (Motor2::Triage); los ejemplos
  le enseñan y «Probar la matriz» los corre todos. Emite `saved` con el agente.
-->
<script>
import closingPreview, { closingVarsText } from './closingPreview';
import ReplyWait from './ReplyWait.vue';
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import ReadyAgentsAPI from 'dashboard/api/readyAgents';
import CaseServicesAPI from 'dashboard/api/caseServices';
import ReadyAgentChat from './ReadyAgentChat.vue';
import AiAgentAttachmentsAPI from 'dashboard/api/aiAgentAttachments';
import AgentFiles from './AgentFiles.vue';
import SourceOrder, { addSource } from './SourceOrder.vue';
import WizardTabs from './WizardTabs.vue';
import SubTabs from './SubTabs.vue';
import AgentVoice from './AgentVoice.vue';
import AgentTone from './AgentTone.vue';
import AgentBusiness from './AgentBusiness.vue';
import FollowUpPlan from './FollowUpPlan.vue';
import AfterHandoff from './AfterHandoff.vue';
import QuoteMode from './QuoteMode.vue';
import QuoteFollow from './QuoteFollow.vue';
import AppointmentTypePicker from './AppointmentTypePicker.vue'; // 2026-12-09

const T = 'READY_AGENTS';
// 2026-12-08 (lo de Atención a prospectos): Cotizaciones al último y, al crear, modo rápido con lo esencial (nombre y
// bandejas, qué atiende y qué sabe); lo demás queda con los valores recomendados.
const STEPS = [
  'agent',
  'business',
  'areas',
  'knows',
  'talk',
  'follow',
  'files',
  'quote',
];
const QUICK_STEPS = ['agent', 'areas', 'knows'];
const AREA_KEYS = ['support', 'sales', 'admin', 'other'];
// Área «Taller» (Motor2::Functions::CustomerWorkshop): lo que viene prendido.
const WORKSHOP_DEFAULTS = {
  on: true,
  status: true,
  booking: false,
  booking_user_ids: [],
  booking_minutes: 30,
  readings: true,
  warranty: true,
  overdue_handoff: true,
  user_id: '',
  team_id: '',
  pickup: '',
  rules: '',
};
const WORKSHOP_FLAGS = ['status', 'booking', 'readings', 'warranty'];
const MAX_EXAMPLES = 20;
// Los ejemplos de la matriz del plan (los mismos que trae el servidor si no se mandan).
const EXAMPLES = {
  support: {
    yes: [
      'No puedo enviar una cotización a pedido',
      'La cotización no se genera',
      'El módulo de facturación no carga',
      'No puedo generar mi factura porque marca error',
    ],
    no: ['Quiero una cotización', 'Mi factura tiene mal el RFC'],
  },
  sales: {
    yes: [
      '¿Qué planes tienen?',
      '¿Cuánto cuestan las licencias?',
      'Quiero una cotización',
      'Quiero cotización para 10 usuarios',
      'Quiero hablar con un vendedor',
      'Quiero una demo',
      'Quiero que un vendedor venga a verme',
      'Quiero contratar',
    ],
    no: [
      'No puedo enviar una cotización a pedido',
      'La cotización no se genera',
    ],
  },
  admin: {
    yes: [
      'Mi factura tiene mal el RFC',
      'Necesito mi factura',
      'Quiero enviar un comprobante de pago',
      'Quiero saber mi saldo',
    ],
    no: [
      'El módulo de facturación no carga',
      'No puedo generar mi factura porque marca error',
    ],
  },
  other: { yes: [], no: [] },
  // Los mismos de Motor2::Functions::CustomerWorkshop::AREA.
  workshop: {
    yes: [
      '¿Ya está mi carro?',
      '¿Cómo va mi camioneta?',
      '¿A qué hora paso por él?',
      'Quiero llevar mi carro a servicio',
      'Mi camioneta hace un ruido, la quiero llevar',
      'Ya tiene 45,000 km',
      'Volvió a fallar lo que le arreglaron',
    ],
    no: ['Mi factura tiene mal el RFC', '¿Cuánto cuesta una afinación?'],
  },
};
const blankWorkshop = () => ({
  ...WORKSHOP_DEFAULTS,
  booking_user_ids: [],
  hours: { from: '', to: '', days: 'weekdays' },
  examples_yes: EXAMPLES.workshop.yes.map(text => ({ text })),
  examples_no: EXAMPLES.workshop.no.map(text => ({ text })),
});
const AREA_DEFAULTS = {
  support: {
    on: true,
    action: 'case',
    details: true,
    case_type_id: '',
    default_service_id: '',
    // Visita técnica (giros que van a domicilio): con quién y cuánto dura.
    appointment_user_ids: [],
    appointment_minutes: '60',
  },
  sales: {
    on: true,
    quote: 'opportunity',
    demo: 'handoff',
    visit: 'handoff',
    // Citas de servicio (estética, consultorio…): duran lo de cada servicio del Catálogo.
    booking: 'handoff',
    appointment_user_ids: [],
    appointment_minutes: '30',
    case_type_id: '',
  },
  admin: { on: true, case: false, case_type_id: '' },
  other: { on: false, name: '', description: '' },
};

const blankArea = key => ({
  ...JSON.parse(JSON.stringify(AREA_DEFAULTS[key])),
  user_id: '',
  team_id: '',
  // En la pantalla: [{ text }]; se mandan como lista de textos.
  examples_yes: EXAMPLES[key].yes.map(text => ({ text })),
  examples_no: EXAMPLES[key].no.map(text => ({ text })),
});

const blank = () => ({
  kind: 'customers',
  name: '',
  display_name: '',
  // 2026-12-10: todo agente listo nace apagado; se prende desde la lista o aquí.
  enabled: false,
  sources: [],
  inbox_ids: [],
  files: {},
  settings: {
    tone: 'empresa', // 2026-12-09: parte de «Cómo habla tu empresa» (AgentTone)
    // «Cómo habla tu empresa» que cambió solo para este agente (AgentVoice).
    voice: {},
    voice_mode: 'company',
    welcome: '',
    // Mensajes finales que manda el sistema (vacío: el agente se despide como antes).
    case_message: '',
    handoff_message: '',
    instructions: '',
    human: 'understand_first',
    not_client: 'serve',
    identify: 'ask',
    // «¿Qué quieres que logre?» (Motor2::Skills::Goal): none | appointment | quote · soft | active.
    goal: 'none',
    goal_mode: 'soft',
    // Lo que comparten los tres agentes (Motor2::Functions::Extras): seguimiento, plazo, recordatorio de cita, cotizar.
    follow_up: { nudges: 2, templates: [], template_days: 2 },
    attend_hours: 1,
    reply_wait: 15, // segundos antes de contestar (Motor2.wait_for)
    appointment_notice: { on: true, template: '' },
    // Un solo tipo de cita para todo el agente (Booking::AgentSettings); vacío = las personas de cada área.
    appointment_type_id: '',
    appointment_offer: 'slots', // slots | link | both
    quote: { mode: 'off', follow_days: 3 },
    user_id: '',
    team_id: '',
    price_source: '',
    business_what: '',
    business_who: '',
    business_coverage: '',
    business_why: '',
    business_practical: '',
    areas: Object.fromEntries(AREA_KEYS.map(k => [k, blankArea(k)])),
    workshop: blankWorkshop(),
  },
});

export default {
  name: 'CustomersAgentModal',
  components: {
    ReplyWait,
    ReadyAgentChat,
    AgentFiles,
    SourceOrder,
    FollowUpPlan,
    AfterHandoff,
    QuoteMode,
    QuoteFollow,
    AgentVoice,
    AgentTone,
    WizardTabs,
    SubTabs,
    AgentBusiness,
    AppointmentTypePicker,
  },
  props: {
    show: { type: Boolean, default: false },
    title: { type: String, default: '' },
    agent: { type: Object, default: null },
    inboxes: { type: Array, default: () => [] },
    takenInboxIds: { type: Array, default: () => [] },
    calendarUsers: { type: Array, default: () => [] },
    sources: { type: Array, default: () => [] },
    caseTypes: { type: Array, default: () => [] },
    // Con el taller activo, «Qué atiende» trae la pestaña «Taller».
    workshopActive: { type: Boolean, default: false },
    // Abrir en un paso (p. ej. ?step=workshop desde Catálogos › Tipos de taller).
    initialStep: { type: String, default: '' },
    // La bienvenida con la que nace un agente nuevo, según su negocio (Motor2::Welcome).
    welcomeDefault: { type: String, default: '' },
    // Los mensajes finales con los que nace un agente nuevo { case, handoff } (Motor2::Welcome::CLOSINGS).
    closingDefaults: { type: Object, default: () => ({}) },
  },
  emits: ['close', 'saved'],
  data() {
    return {
      form: blank(),
      saving: false,
      step: 'agent',
      openArea: 'support',
      matrix: null,
      matrixRunning: false,
      services: [], // Servicios afectados del catálogo de casos (marco de referencia de Soporte)
      suggesting: false,
      pendingFiles: [],
      quick: false,
    };
  },
  computed: {
    // Variables de los mensajes finales (sin {{cita}}: este agente no cierra al agendar).
    closingVars() {
      return {
        vars: closingVarsText([
          'contacto',
          'agente',
          'asesor',
          'cuando',
          'folio',
        ]),
      };
    },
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
    // «Qué atiende» usa todo el ancho (las áreas en dos columnas, sin el chat de prueba).
    wide() {
      return this.step === 'areas';
    },
    ...mapGetters({
      agents: 'agents/getAgents',
      teams: 'teams/getTeams',
      currentUserId: 'getCurrentUserID',
    }),
    steps() {
      return this.quick ? QUICK_STEPS : STEPS;
    },
    quickHeader() {
      const base = this.c(
        this.workshopActive ? 'SUBTITLE_WORKSHOP' : 'SUBTITLE'
      );
      if (this.agent) return base;
      return `${base} ${this.quick ? this.t('QUICK.ON') : this.t('QUICK.OFF')}`;
    },
    // Las bandejas donde atiende (Seguimiento › Después de 24 h, por canal).
    selectedInboxes() {
      return this.inboxes
        .filter(i => this.form.inbox_ids.includes(i.id))
        .map(i => ({ id: i.id, name: i.name, channel_type: i.channel_type }));
    },
    // Lo que no tiene área (o un área sin persona) siempre va a alguien.
    hasHandoff() {
      const s = this.form.settings;
      if (s.user_id || s.team_id) return true;
      return this.areasOn.every(
        k => this.area(k).user_id || this.area(k).team_id
      );
    },
    workshopFlags() {
      return WORKSHOP_FLAGS;
    },
    // «Taller» va antes de «Otra», solo con el taller activo.
    areaKeys() {
      if (!this.workshopActive) return AREA_KEYS;
      return [...AREA_KEYS.slice(0, -1), 'workshop', 'other'];
    },
    talkOptions() {
      return {
        human: ['understand_first', 'now'],
        not_client: ['serve', 'handoff'],
        identify: ['ask', 'no'],
      };
    },
    stepLabels() {
      return Object.fromEntries(this.steps.map(s => [s, this.c(`STEPS.${s}`)]));
    },
    stepIndex() {
      return this.steps.indexOf(this.step);
    },
    isLast() {
      return this.stepIndex === this.steps.length - 1;
    },
    agentReady() {
      return !!(this.form.name.trim() && this.form.inbox_ids.length);
    },
    hasCatalog() {
      return this.sources.some(s => s.key === 'catalog');
    },
    // Con tipo de cita, quién atiende y cuánto dura salen del tipo: no se piden en las áreas.
    typed() {
      return !!this.form.settings.appointment_type_id;
    },
    // Alguna área (o el taller) agenda: entonces se puede elegir el tipo de cita.
    agendaOn() {
      return this.takesAppointments || !!this.form.settings.workshop?.booking;
    },
    // Agenda demos o visitas (Comercial) o visitas técnicas (Soporte).
    takesAppointments() {
      const sales = this.area('sales');
      return (
        this.area('support').action === 'visit' ||
        sales.demo === 'appointment' ||
        sales.visit === 'appointment' ||
        sales.booking === 'appointment'
      );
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
    // Pestañas de «Qué atiende»: el nombre del área (y «apagada» si no la atiende).
    areaTabs() {
      return this.areaKeys.map(key => ({
        key,
        label: this.area(key).on
          ? this.areaTitle(key)
          : `${this.areaTitle(key)} ${this.c('AREA_OFF')}`,
      }));
    },
    areasOn() {
      return this.areaKeys.filter(k => this.area(k).on);
    },
    canSave() {
      return this.agentReady && this.areasOn.length > 0 && this.hasHandoff;
    },
    cannedSource() {
      return this.sources.find(s => s.key === 'canned_response');
    },
    otherSources() {
      return this.sources.filter(
        s => s.key !== 'canned_response' && s.kind !== 'catalog'
      );
    },
    // 2026-12-08: las que no tienen nada todavía, aparte (si ya estaban marcadas, se quedan a la vista).
    mainSources() {
      return this.otherSources.filter(
        s => !s.empty || this.form.sources.includes(s.key)
      );
    },
    emptySources() {
      return this.otherSources.filter(
        s => s.empty && !this.form.sources.includes(s.key)
      );
    },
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
      return [
        ...options,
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
    matrixOk() {
      return (this.matrix || []).filter(r => r.ok).length;
    },
  },
  watch: {
    // Cada paso empieza arriba.
    step() {
      this.$nextTick(() => {
        if (this.$refs.stepForm) this.$refs.stepForm.scrollTop = 0;
      });
    },
    show: {
      immediate: true,
      handler(open) {
        if (open) {
          this.reset();
          this.loadServices();
        }
      },
    },
  },
  methods: {
    t(key, params) {
      return this.$t(`${T}.${key}`, params);
    },
    c(key, params) {
      return this.$t(`${T}.CUSTOMERS.${key}`, params);
    },
    closingPreview(text) {
      return closingPreview(text, {
        agent: this.form.display_name || '',
        folio: 'C-1024',
      });
    },
    reset() {
      const base = blank();
      if (this.agent) {
        const saved = JSON.parse(JSON.stringify(this.agent));
        const settings = saved.settings || {};
        this.form = {
          ...base,
          ...saved,
          files: saved.files || {},
          settings: {
            ...base.settings,
            ...settings,
            user_id: settings.user_id || '',
            team_id: settings.team_id || '',
            price_source: settings.price_source || 'canned',
            areas: this.areasOf(settings.areas || {}),
            // Los agentes de antes no tenían esto: queda apagado hasta que lo prendan.
            follow_up: {
              nudges: 0,
              templates: [],
              template_days: 2,
              ...(settings.follow_up || {}),
            },
            attend_hours: settings.attend_hours ?? 0,
            appointment_notice: {
              on: false,
              template: '',
              ...(settings.appointment_notice || {}),
            },
            quote: { mode: 'off', follow_days: 3, ...(settings.quote || {}) },
            workshop: this.workshopOf(settings.workshop || {}),
            appointment_type_id: settings.appointment_type_id || '',
            appointment_offer: settings.appointment_offer || 'slots',
          },
        };
      } else {
        const hasCatalog = this.sources.some(s => s.kind === 'catalog');
        base.settings.price_source = hasCatalog ? 'catalog' : 'canned';
        base.settings.quote.mode = hasCatalog ? 'draft' : 'off';
        // Lo que no tiene área va a quien lo crea (lo puede cambiar en «Cómo platica»).
        base.settings.user_id = this.currentUserId || '';
        base.settings.welcome = this.welcomeDefault;
        base.settings.case_message = this.closingDefaults.case || '';
        base.settings.handoff_message = this.closingDefaults.handoff || '';
        this.form = base;
      }
      this.quick = !this.agent;
      // ?step=workshop (desde Catálogos › Tipos de taller): «Qué atiende» › Taller.
      const toWorkshop =
        this.agent && this.workshopActive && this.initialStep === 'workshop';
      this.step = toWorkshop ? 'areas' : 'agent';
      this.openArea = toWorkshop ? 'workshop' : 'support';
      this.pendingFiles = [];
      this.matrix = null;
      this.$store.dispatch('agents/get');
      this.$store.dispatch('teams/get');
    },
    // Lo guardado sobre los valores de cada área (los ejemplos guardados mandan, aunque estén vacíos).
    areasOf(saved) {
      return Object.fromEntries(
        AREA_KEYS.map(key => {
          const area = { ...blankArea(key), ...(saved[key] || {}) };
          ['examples_yes', 'examples_no'].forEach(field => {
            area[field] = Array.isArray(saved[key]?.[field])
              ? saved[key][field].map(text => ({ text }))
              : blankArea(key)[field];
          });
          area.user_id = area.user_id || '';
          area.team_id = area.team_id || '';
          area.case_type_id = area.case_type_id || '';
          area.rules = area.rules || '';
          area.hours = {
            from: '',
            to: '',
            days: 'weekdays',
            ...(area.hours || {}),
          };
          if (key === 'support')
            area.default_service_id = area.default_service_id || '';
          return [key, area];
        })
      );
    },
    // Lo guardado del área «Taller» sobre sus valores (los ejemplos guardados mandan, aunque estén vacíos).
    workshopOf(saved) {
      const base = blankWorkshop();
      const w = { ...base, ...saved };
      ['examples_yes', 'examples_no'].forEach(field => {
        w[field] = Array.isArray(saved[field])
          ? saved[field].map(text => ({ text }))
          : base[field];
      });
      w.booking_user_ids = [...(saved.booking_user_ids || [])];
      w.user_id = w.user_id || '';
      w.team_id = w.team_id || '';
      w.rules = w.rules || '';
      w.hours = { ...base.hours, ...(saved.hours || {}) };
      return w;
    },
    go(step) {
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
    toggleInbox(id) {
      const ids = this.form.inbox_ids;
      this.form.inbox_ids = ids.includes(id)
        ? ids.filter(i => i !== id)
        : [...ids, id];
    },
    toggleSource(key) {
      const list = this.form.sources;
      this.form.sources = list.includes(key)
        ? list.filter(k => k !== key)
        : addSource(list, key);
    },
    // El horario del área (vacío = sin horario propio).
    hoursOf(key) {
      const area = this.area(key);
      if (!area.hours)
        this.$set(area, 'hours', { from: '', to: '', days: 'weekdays' });
      return area.hours;
    },
    area(key) {
      if (key === 'workshop') return this.form.settings.workshop;
      return this.form.settings.areas[key];
    },
    areaTitle(key) {
      if (key === 'other' && this.area('other').name.trim())
        return this.area('other').name.trim();
      return this.c(`AREAS.${key}.TITLE`);
    },
    addExample(key, field) {
      const list = this.area(key)[field];
      if (list.length < MAX_EXAMPLES) list.push({ text: '' });
    },
    removeExample(key, field, index) {
      this.area(key)[field].splice(index, 1);
    },
    // Los ejemplos de sí y no de las áreas prendidas, con el vocabulario de su negocio.
    async suggestExamples() {
      this.suggesting = true;
      try {
        const { data } = await ReadyAgentsAPI.suggest(
          'areas',
          this.form.settings,
          this.areasOn
        );
        Object.entries(data || {}).forEach(([key, row]) => {
          const area = this.area(key);
          if (!area) return;
          if (row.yes?.length)
            area.examples_yes = row.yes.map(text => ({ text }));
          if (row.no?.length) area.examples_no = row.no.map(text => ({ text }));
        });
        useAlert(this.c('SUGGEST_DONE'));
      } catch (e) {
        useAlert(this.c('SUGGEST_ERROR'));
      } finally {
        this.suggesting = false;
      }
    },
    async loadServices() {
      try {
        const { data } = await CaseServicesAPI.getAll();
        this.services = (data.case_services || []).filter(s => s.active);
      } catch (e) {
        this.services = [];
      }
    },
    casesOf(klass) {
      return this.caseTypes.filter(ct => ct.case_class === klass);
    },
    salesAppointments() {
      const sales = this.area('sales');
      return (
        sales.demo === 'appointment' ||
        sales.visit === 'appointment' ||
        sales.booking === 'appointment'
      );
    },
    toggleCalendarUser(id, key = 'sales') {
      const area = this.area(key);
      const ids = (area.appointment_user_ids || []).map(String);
      const user = String(id);
      area.appointment_user_ids = ids.includes(user)
        ? ids.filter(i => i !== user)
        : [...ids, user];
    },
    toggleWorkshopUser(id) {
      const w = this.form.settings.workshop;
      const ids = (w.booking_user_ids || []).map(String);
      const user = String(id);
      w.booking_user_ids = ids.includes(user)
        ? ids.filter(i => i !== user)
        : [...ids, user];
    },
    workshopUserOn(id) {
      return (this.form.settings.workshop.booking_user_ids || [])
        .map(String)
        .includes(String(id));
    },
    calendarUserOn(id, key = 'sales') {
      return (this.area(key).appointment_user_ids || [])
        .map(String)
        .includes(String(id));
    },
    payload() {
      const { settings } = this.form;
      const areas = Object.fromEntries(
        AREA_KEYS.map(key => {
          const area = settings.areas[key];
          return [
            key,
            {
              ...area,
              examples_yes: area.examples_yes
                .map(e => e.text.trim())
                .filter(Boolean),
              examples_no: area.examples_no
                .map(e => e.text.trim())
                .filter(Boolean),
            },
          ];
        })
      );
      const texts = list => list.map(e => e.text.trim()).filter(Boolean);
      const workshop = {
        ...settings.workshop,
        examples_yes: texts(settings.workshop.examples_yes),
        examples_no: texts(settings.workshop.examples_no),
      };
      return {
        ...this.form,
        name: this.form.name.trim() || 'Agente',
        settings: { ...settings, areas, workshop },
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
    // «Probar la matriz»: cada ejemplo sí/no por el clasificador.
    async runMatrix() {
      if (this.matrixRunning) return;
      this.matrixRunning = true;
      try {
        const { data } = await ReadyAgentsAPI.matrix(this.payload(), {
          id: this.agent && this.agent.id,
        });
        this.matrix = data.rows || [];
      } catch (e) {
        useAlert(e.response?.data?.error || this.c('MATRIX.ERROR'));
      } finally {
        this.matrixRunning = false;
      }
    },
    matrixRow(row) {
      return this.c('MATRIX.ROW', {
        icon: row.ok ? '✅' : '❌',
        example: row.example,
        line: this.matrixLine(row),
      });
    },
    matrixLine(row) {
      const expected =
        row.kind === 'yes'
          ? this.areaTitle(row.area)
          : this.c('MATRIX.NOT', { area: this.areaTitle(row.area) });
      const got =
        row.got && row.got !== 'none'
          ? this.areaTitle(row.got)
          : this.c('MATRIX.NONE');
      return this.c('MATRIX.LINE', { expected, got });
    },
  },
};
</script>

<template>
  <woot-modal :show="show" size="large" :on-close="() => $emit('close')">
    <div class="flex flex-col h-[85vh] min-h-0">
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
        <form
          ref="stepForm"
          class="ready-form flex flex-col gap-2.5 overflow-y-auto !p-0 !pr-1 !self-stretch"
          :class="{ 'md:col-span-2': wide }"
          @submit.prevent="isLast || agent ? save() : next()"
        >
          <p v-if="!wide" class="m-0 text-xs text-slate-500">
            {{ c(`STEP_HINTS.${step}`) }}
          </p>

          <!-- 1 · El agente y sus bandejas -->
          <template v-if="step === 'agent'">
            <div class="grid grid-cols-2 gap-3">
              <label class="block">
                <span class="field-label">{{ t('FIELDS.NAME') }}</span>
                <input
                  v-model="form.name"
                  type="text"
                  :placeholder="c('NAME_PLACEHOLDER')"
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
            <div class="grid grid-cols-2 gap-3">
              <label class="block">
                <span class="field-label">{{ c('GOAL.LABEL') }}</span>
                <select v-model="form.settings.goal">
                  <option
                    v-for="goal in ['none', 'appointment', 'quote']"
                    :key="goal"
                    :value="goal"
                  >
                    {{ c(`GOAL.${goal}`) }}
                  </option>
                </select>
              </label>
              <label v-if="form.settings.goal !== 'none'" class="block">
                <span class="field-label">{{ c('GOAL.MODE') }}</span>
                <select v-model="form.settings.goal_mode">
                  <option
                    v-for="mode in ['soft', 'active']"
                    :key="mode"
                    :value="mode"
                  >
                    {{ c(`GOAL.${mode}`) }}
                  </option>
                </select>
              </label>
            </div>
            <p class="m-0 -mt-1 text-xs text-slate-500">
              {{ c(`GOAL.HINT_${form.settings.goal}`) }}
            </p>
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
              <p class="m-0 mt-1 text-xs text-slate-500">
                {{ c('PAIR_HINT') }}
              </p>
            </div>
            <label
              class="flex items-center gap-2 text-sm font-medium text-slate-800 dark:text-slate-100"
            >
              <input v-model="form.enabled" type="checkbox" class="!m-0" />
              {{ t('FIELDS.ENABLED') }}
            </label>
          </template>

          <!-- 2 · Tu negocio -->
          <template v-if="step === 'business'">
            <AgentBusiness v-model="form.settings" />
            <AgentVoice v-model="form.settings" />
          </template>

          <!-- 3 · Qué atiende: las áreas -->
          <template v-if="step === 'areas'">
            <p v-if="!areasOn.length" class="m-0 text-xs text-red-600">
              {{ c('AREAS_NONE') }}
            </p>
            <!-- 2026-12-09: un solo tipo de cita para todo el agente (con tipo: sin personas ni minutos en las áreas) -->
            <div
              v-if="agendaOn"
              class="flex flex-col gap-2 p-3 rounded-lg bg-slate-25 dark:bg-slate-800"
              data-test="customers-appointment-type"
            >
              <AppointmentTypePicker
                v-model="form.settings.appointment_type_id"
                :offer.sync="form.settings.appointment_offer"
              />
            </div>
            <!-- Las áreas en pestañas (las mismas de Kontrolya); dentro, «Atender esta área» -->
            <SubTabs v-model="openArea" :tabs="areaTabs" />
            <section
              v-for="key in areaKeys"
              v-show="openArea === key"
              :key="key"
              class="flex flex-col gap-2"
            >
              <div class="flex flex-wrap items-center justify-between gap-2">
                <label class="flex items-center gap-2 text-sm">
                  <input
                    v-model="area(key).on"
                    type="checkbox"
                    class="!m-0"
                    :aria-label="areaTitle(key)"
                  />
                  <span class="font-medium">{{ c('AREA_ON') }}</span>
                  <span class="text-xs text-slate-500">
                    {{ c(`AREAS.${key}.ABOUT`) }}
                  </span>
                </label>
                <!-- Cualquier giro: los ejemplos de sí y no con el vocabulario de su negocio («Tu empresa»). -->
                <woot-button
                  v-if="area(key).on && key !== 'workshop'"
                  size="small"
                  variant="smooth"
                  icon="wand"
                  type="button"
                  :title="c('SUGGEST_EXAMPLES_HINT')"
                  :is-loading="suggesting"
                  @click="suggestExamples"
                >
                  {{ c('SUGGEST_EXAMPLES') }}
                </woot-button>
              </div>
              <div
                v-if="area(key).on"
                class="grid grid-cols-1 gap-x-6 gap-y-2 md:grid-cols-2"
              >
                <!-- Izquierda: cómo se reconoce -->
                <div class="flex flex-col gap-2">
                  <template v-if="key === 'other'">
                    <label class="block">
                      <span class="field-label">{{ c('OTHER.NAME') }}</span>
                      <input
                        v-model="area('other').name"
                        type="text"
                        maxlength="60"
                        :placeholder="c('OTHER.NAME_PLACEHOLDER')"
                      />
                    </label>
                    <label class="block">
                      <span class="field-label">{{
                        c('OTHER.DESCRIPTION')
                      }}</span>
                      <textarea
                        v-model="area('other').description"
                        rows="2"
                        maxlength="300"
                        :placeholder="c('OTHER.DESCRIPTION_PLACEHOLDER')"
                      />
                    </label>
                  </template>

                  <!-- Cómo se reconoce: ejemplos sí / no -->
                  <div
                    v-for="field in ['examples_yes', 'examples_no']"
                    :key="field"
                  >
                    <span class="field-label">
                      {{
                        c(
                          field === 'examples_yes'
                            ? 'EXAMPLES.YES'
                            : 'EXAMPLES.NO'
                        )
                      }}
                    </span>
                    <div
                      v-for="(e, i) in area(key)[field]"
                      :key="i"
                      class="flex items-center gap-1 mb-1"
                    >
                      <input
                        v-model="e.text"
                        type="text"
                        maxlength="200"
                        class="flex-1 !mb-0 h-8 text-sm"
                        :placeholder="c('EXAMPLES.PLACEHOLDER')"
                      />
                      <button
                        type="button"
                        class="px-1 text-slate-400 hover:text-red-600"
                        :title="c('EXAMPLES.REMOVE')"
                        @click="removeExample(key, field, i)"
                      >
                        <fluent-icon icon="dismiss" size="14" />
                      </button>
                    </div>
                    <button
                      type="button"
                      class="text-xs text-woot-600 hover:underline"
                      @click="addExample(key, field)"
                    >
                      {{ c('EXAMPLES.ADD') }}
                    </button>
                  </div>
                </div>
                <!-- Derecha: qué hace, a quién lo pasa, reglas y horario -->
                <div class="flex flex-col gap-2">
                  <!-- Qué hace -->
                  <template v-if="key === 'support'">
                    <span class="field-label">{{ c('SUPPORT.ACTION') }}</span>
                    <label
                      v-for="value in ['case', 'handoff', 'visit']"
                      :key="value"
                      class="flex items-center gap-2 text-sm"
                    >
                      <input
                        v-model="area('support').action"
                        type="radio"
                        class="!m-0"
                        :value="value"
                      />
                      {{ c(`SUPPORT.ACTIONS.${value}`) }}
                    </label>
                    <label
                      v-if="area('support').action === 'case'"
                      class="block"
                    >
                      <span class="field-label">{{ c('CASE_TYPE') }}</span>
                      <select v-model="area('support').case_type_id">
                        <option value="">{{ c('CASE_TYPE_FIRST') }}</option>
                        <option
                          v-for="ct in casesOf('support')"
                          :key="ct.id"
                          :value="ct.id"
                        >
                          {{ ct.name }}
                        </option>
                      </select>
                    </label>
                    <div v-if="area('support').action === 'visit' && !typed">
                      <span class="field-label">{{
                        t('FIELDS.APPOINTMENT_USERS')
                      }}</span>
                      <p
                        v-if="!calendarUsers.length"
                        class="m-0 text-xs text-amber-700"
                      >
                        {{ t('FIELDS.NO_CALENDARS') }}
                      </p>
                      <label
                        v-for="u in calendarUsers"
                        :key="u.id"
                        class="flex items-center gap-2 text-sm"
                      >
                        <input
                          type="checkbox"
                          class="!m-0"
                          :checked="calendarUserOn(u.id, 'support')"
                          @change="toggleCalendarUser(u.id, 'support')"
                        />
                        {{ u.name }}
                      </label>
                      <p class="m-0 text-xs text-slate-500">
                        {{ c('SUPPORT.VISIT_HINT') }}
                      </p>
                    </div>
                    <label class="flex items-center gap-2 text-sm">
                      <input
                        v-model="area('support').details"
                        type="checkbox"
                        class="!m-0"
                      />
                      {{ c('SUPPORT.DETAILS') }}
                    </label>
                    <label v-if="services.length" class="block">
                      <span class="field-label">{{
                        c('SUPPORT.DEFAULT_SERVICE')
                      }}</span>
                      <select v-model="area('support').default_service_id">
                        <option value="">
                          {{ c('SUPPORT.DEFAULT_SERVICE_NONE') }}
                        </option>
                        <option v-for="s in services" :key="s.id" :value="s.id">
                          {{ s.name }}
                        </option>
                      </select>
                      <span class="block mt-1 text-xs text-slate-500">
                        {{ c('SUPPORT.DEFAULT_SERVICE_HELP') }}
                      </span>
                    </label>
                    <p class="m-0 text-xs text-slate-500">
                      {{ c('SUPPORT.SEVERITY') }}
                    </p>
                    <p class="m-0 text-xs text-slate-500">
                      {{ c('SUPPORT.EVIDENCE') }}
                    </p>
                  </template>

                  <template v-if="key === 'sales'">
                    <div
                      v-for="field in ['quote', 'demo', 'visit', 'booking']"
                      :key="field"
                    >
                      <span class="field-label">{{
                        c(`SALES.${field}.LABEL`)
                      }}</span>
                      <select v-model="area('sales')[field]">
                        <option
                          v-for="value in field === 'quote'
                            ? ['opportunity', 'handoff']
                            : ['handoff', 'appointment']"
                          :key="value"
                          :value="value"
                        >
                          {{ c(`SALES.${field}.${value}`) }}
                        </option>
                      </select>
                      <p
                        v-if="
                          field === 'booking' &&
                          area('sales').booking === 'appointment'
                        "
                        class="m-0 mt-1 text-xs text-slate-500"
                      >
                        {{ c('SALES.booking.HINT') }}
                      </p>
                    </div>
                    <label
                      v-if="area('sales').quote === 'opportunity'"
                      class="block"
                    >
                      <span class="field-label">{{ c('CASE_TYPE') }}</span>
                      <select v-model="area('sales').case_type_id">
                        <option value="">{{ c('CASE_TYPE_FIRST') }}</option>
                        <option
                          v-for="ct in casesOf('commercial')"
                          :key="ct.id"
                          :value="ct.id"
                        >
                          {{ ct.name }}
                        </option>
                      </select>
                    </label>
                    <div v-if="salesAppointments() && !typed">
                      <span class="field-label">{{
                        t('FIELDS.APPOINTMENT_USERS')
                      }}</span>
                      <p
                        v-if="!calendarUsers.length"
                        class="m-0 text-xs text-amber-700"
                      >
                        {{ t('FIELDS.NO_CALENDARS') }}
                      </p>
                      <label
                        v-for="u in calendarUsers"
                        :key="u.id"
                        class="flex items-center gap-2 text-sm"
                      >
                        <input
                          type="checkbox"
                          class="!m-0"
                          :checked="calendarUserOn(u.id)"
                          @change="toggleCalendarUser(u.id)"
                        />
                        {{ u.name }}
                      </label>
                    </div>
                    <p class="m-0 text-xs text-slate-500">
                      {{ c('SALES.EVIDENCE') }}
                    </p>
                  </template>

                  <template v-if="key === 'admin'">
                    <label class="flex items-center gap-2 text-sm">
                      <input
                        v-model="area('admin').case"
                        type="checkbox"
                        class="!m-0"
                      />
                      {{ c('ADMIN.CASE') }}
                    </label>
                    <label v-if="area('admin').case" class="block">
                      <span class="field-label">{{ c('CASE_TYPE') }}</span>
                      <select v-model="area('admin').case_type_id">
                        <option value="">{{ c('CASE_TYPE_FIRST') }}</option>
                        <option
                          v-for="ct in caseTypes"
                          :key="ct.id"
                          :value="ct.id"
                        >
                          {{ ct.name }}
                        </option>
                      </select>
                    </label>
                    <p class="m-0 text-xs text-slate-500">
                      {{ c('ADMIN.NO_SOURCES') }}
                    </p>
                  </template>

                  <!-- Taller: lo propio (Motor2::Skills::Workshop) -->
                  <template v-if="key === 'workshop'">
                    <label
                      v-for="flag in workshopFlags"
                      :key="flag"
                      class="flex items-start gap-2 text-sm"
                    >
                      <input
                        v-model="form.settings.workshop[flag]"
                        type="checkbox"
                        class="!m-0 mt-0.5"
                      />
                      <span>
                        <span class="font-medium">{{
                          c(`WORKSHOP.${flag}`)
                        }}</span>
                        <span class="block text-xs text-slate-500">
                          {{ c(`WORKSHOP.${flag}_HINT`) }}
                        </span>
                      </span>
                    </label>
                    <div
                      v-if="form.settings.workshop.booking && !typed"
                      class="p-2 ml-6 rounded-md bg-slate-25 dark:bg-slate-800"
                    >
                      <span class="field-label">{{
                        c('WORKSHOP.BOOKING_USERS')
                      }}</span>
                      <p
                        v-if="!calendarUsers.length"
                        class="m-0 text-xs text-amber-700"
                      >
                        {{ t('FIELDS.NO_CALENDARS') }}
                      </p>
                      <label
                        v-for="u in calendarUsers"
                        :key="u.id"
                        class="flex items-center gap-2 text-sm"
                      >
                        <input
                          type="checkbox"
                          class="!m-0"
                          :checked="workshopUserOn(u.id)"
                          @change="toggleWorkshopUser(u.id)"
                        />
                        {{ u.name }}
                      </label>
                      <label class="block mt-2">
                        <span class="field-label">{{
                          c('WORKSHOP.BOOKING_MINUTES')
                        }}</span>
                        <input
                          v-model.number="
                            form.settings.workshop.booking_minutes
                          "
                          type="number"
                          min="15"
                          max="480"
                          step="15"
                          class="!w-28"
                        />
                      </label>
                    </div>
                    <label class="block">
                      <span class="field-label">{{
                        c('WORKSHOP.PICKUP')
                      }}</span>
                      <textarea
                        v-model="form.settings.workshop.pickup"
                        rows="2"
                        :placeholder="c('WORKSHOP.PICKUP_PLACEHOLDER')"
                      />
                    </label>
                    <label class="flex items-start gap-2 text-sm">
                      <input
                        v-model="form.settings.workshop.overdue_handoff"
                        type="checkbox"
                        class="!m-0 mt-0.5"
                      />
                      <span>{{ c('WORKSHOP.OVERDUE_HANDOFF') }}</span>
                    </label>
                    <p class="m-0 text-xs text-slate-500">
                      {{ c('WORKSHOP.ALWAYS') }}
                    </p>
                  </template>

                  <!-- A quién se pasa -->
                  <div class="grid grid-cols-2 gap-2">
                    <label class="block">
                      <span class="field-label">{{ c('AREA_USER') }}</span>
                      <select v-model="area(key).user_id">
                        <option value="">{{ c('GENERAL') }}</option>
                        <option v-for="u in agents" :key="u.id" :value="u.id">
                          {{ u.name }}
                        </option>
                      </select>
                    </label>
                    <label class="block">
                      <span class="field-label">{{ c('AREA_TEAM') }}</span>
                      <select v-model="area(key).team_id">
                        <option value="">{{ t('FIELDS.NO_TEAM') }}</option>
                        <option
                          v-for="team in teams"
                          :key="team.id"
                          :value="team.id"
                        >
                          {{ team.name }}
                        </option>
                      </select>
                    </label>
                  </div>
                  <!-- Reglas propias del área y su horario (Motor2::Skills::AreaRules) -->
                  <label class="block">
                    <span class="field-label">{{ c('RULES.LABEL') }}</span>
                    <textarea
                      v-model="area(key).rules"
                      rows="2"
                      maxlength="800"
                      :placeholder="c(`RULES.PLACEHOLDER.${key}`)"
                    />
                  </label>
                  <div class="flex flex-wrap items-center gap-2 text-sm">
                    <span>{{ c('RULES.HOURS') }}</span>
                    <input
                      v-model="hoursOf(key).from"
                      type="time"
                      class="!mb-0 !w-28"
                    />
                    <span>{{ c('RULES.TO') }}</span>
                    <input
                      v-model="hoursOf(key).to"
                      type="time"
                      class="!mb-0 !w-28"
                    />
                    <select v-model="hoursOf(key).days" class="!mb-0 !w-40">
                      <option
                        v-for="d in ['weekdays', 'saturday', 'all']"
                        :key="d"
                        :value="d"
                      >
                        {{ c(`RULES.DAYS.${d}`) }}
                      </option>
                    </select>
                  </div>
                  <p class="m-0 text-xs text-slate-500">
                    {{ c('RULES.HOURS_HINT') }}
                  </p>
                </div>
              </div>
            </section>
          </template>

          <!-- 4 · Qué sabe -->
          <template v-if="step === 'knows'">
            <fieldset
              class="flex flex-col gap-1 p-2 m-0 border rounded-md border-slate-100 dark:border-slate-700"
            >
              <legend
                class="px-1 text-xs font-medium text-slate-600 dark:text-slate-300"
              >
                {{ t('KNOWS.PRICES.QUESTION') }}
              </legend>
              <label
                v-for="option in priceOptions"
                :key="option.value"
                class="flex items-start gap-2 text-sm cursor-pointer text-slate-700 dark:text-slate-200"
              >
                <input
                  v-model="form.settings.price_source"
                  type="radio"
                  class="!m-0 mt-1 shrink-0"
                  :value="option.value"
                />
                <span>
                  {{ option.label }}
                  <span
                    v-if="option.about"
                    class="block text-xs text-slate-500"
                  >
                    {{ option.about }}
                  </span>
                </span>
              </label>
              <p
                v-if="priceSheetFaq"
                class="m-0 text-xs text-amber-700 dark:text-amber-400"
              >
                {{ t('KNOWS.PRICES.SHEET_FAQ') }}
              </p>
            </fieldset>
            <div
              class="p-2 text-xs rounded-md bg-slate-25 dark:bg-slate-800 text-slate-600 dark:text-slate-300"
            >
              <span class="block font-medium">{{ t('KNOWS.CANNED') }}</span>
              <span v-if="cannedSource">{{ cannedSource.about }}</span>
              <span v-else class="text-amber-700">{{
                t('KNOWS.NO_CANNED')
              }}</span>
            </div>
            <p v-if="!otherSources.length" class="m-0 text-xs text-slate-500">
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
              v-if="emptySources.length"
              class="text-xs text-slate-600 dark:text-slate-300"
            >
              <summary class="cursor-pointer">
                {{ t('KNOWS.GROUP_EMPTY', { n: emptySources.length }) }}
              </summary>
              <p
                v-for="src in emptySources"
                :key="src.key"
                class="m-0 mt-1 text-sm"
              >
                {{ src.name }} · {{ src.about }}
              </p>
            </details>
            <SourceOrder v-model="form.sources" :sources="sources" />
            <p class="m-0 text-xs text-slate-500">{{ c('KNOWS_HINT') }}</p>
          </template>

          <!-- Imágenes y archivos -->
          <template v-if="step === 'files'">
            <AgentFiles
              v-model="form.files"
              kind="customers"
              :agent-id="agent ? agent.id : null"
              @pending="pendingFiles = $event"
            />
          </template>

          <!-- 5 · Cómo platica -->
          <template v-if="step === 'talk'">
            <label class="block">
              <span class="field-label">{{ t('TALK.WELCOME') }}</span>
              <textarea
                v-model="form.settings.welcome"
                rows="2"
                maxlength="500"
                :placeholder="c('WELCOME_PLACEHOLDER')"
              />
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
                v-for="field in ['case_message', 'handoff_message']"
                :key="field"
                class="block"
              >
                <span class="field-label">{{ c(`CLOSING.${field}`) }}</span>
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
            <div
              v-for="rule in ['human', 'not_client', 'identify']"
              :key="rule"
            >
              <span class="field-label">{{ c(`TALK.${rule}.LABEL`) }}</span>
              <label
                v-for="value in talkOptions[rule]"
                :key="value"
                class="flex items-start gap-2 text-sm"
              >
                <input
                  v-model="form.settings[rule]"
                  type="radio"
                  class="!m-0 mt-1"
                  :value="value"
                />
                {{ c(`TALK.${rule}.${value}`) }}
              </label>
            </div>
            <p class="m-0 text-xs text-slate-500">{{ c('TALK.MULTI') }}</p>
            <div class="grid grid-cols-2 gap-2">
              <label class="block">
                <span class="field-label">{{ c('GENERAL_USER') }}</span>
                <select v-model="form.settings.user_id">
                  <option value="">{{ t('FIELDS.CHOOSE_PERSON') }}</option>
                  <option v-for="u in agents" :key="u.id" :value="u.id">
                    {{ u.name }}
                  </option>
                </select>
              </label>
              <label class="block">
                <span class="field-label">{{ c('GENERAL_TEAM') }}</span>
                <select v-model="form.settings.team_id">
                  <option value="">{{ t('FIELDS.NO_TEAM') }}</option>
                  <option v-for="team in teams" :key="team.id" :value="team.id">
                    {{ team.name }}
                  </option>
                </select>
              </label>
            </div>
          </template>

          <!-- Cotizaciones (área Comercial): borrador para el vendedor o se la manda (Motor2::Skills::Quote) -->
          <template v-if="step === 'quote'">
            <p v-if="!area('sales').on" class="m-0 text-xs text-amber-700">
              {{ c('QUOTE_NEEDS_SALES') }}
            </p>
            <QuoteMode
              v-model="form.settings.quote"
              :has-catalog="hasCatalog"
              :templates="waTemplates"
              follow-elsewhere
              @goFollow="go('follow')"
            />
            <p class="m-0 text-xs text-slate-500">{{ c('QUOTE_HINT') }}</p>
          </template>

          <!-- Seguimiento: si deja de contestar, el plazo del equipo y el recordatorio de la cita -->
          <!-- Seguimiento por etapa (2026-12-08, como en Atención a prospectos): solo corre el de la etapa en que está -->
          <template v-if="step === 'follow'">
            <p
              class="p-2 m-0 text-xs rounded-md bg-woot-25 text-woot-800 dark:bg-woot-900/30 dark:text-woot-100"
            >
              {{ t('FOLLOW_STAGES.NOTE_CUSTOMERS') }}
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
                kind="customers"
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
                  @click="go('quote')"
                >
                  {{ t('FOLLOW_STAGES.GO_QUOTE') }}
                </button>
              </p>
            </section>
            <section class="flex flex-col gap-2" data-test="follow-stage-team">
              <h4 class="m-0 text-sm font-semibold">
                {{ t('FOLLOW_STAGES.TEAM') }}
              </h4>
              <AfterHandoff
                v-model="form.settings"
                :templates="waTemplates"
                :inbox-ids="form.inbox_ids"
                :appointments="takesAppointments"
              />
            </section>
          </template>

          <!-- 6 · Indicaciones -->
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

          <!-- 7 · Pruébalo: la matriz y el chat -->
          <!-- Al final: listo para guardar; en «Qué atiende»: probar la matriz de las áreas -->
          <template v-if="isLast || step === 'areas'">
            <p
              v-if="isLast"
              class="m-0 text-sm text-slate-700 dark:text-slate-200"
            >
              {{ t('STEP_TEST.READY', { name: form.name.trim() || '—' }) }}
            </p>
            <p
              v-if="isLast && !form.enabled"
              class="m-0 text-xs text-amber-700 dark:text-amber-400"
            >
              {{ t('STEP_TEST.OFF') }}
            </p>
            <div
              v-if="step === 'areas'"
              class="p-2 rounded-md bg-slate-25 dark:bg-slate-800"
            >
              <div class="flex items-center justify-between gap-2">
                <span
                  class="text-sm font-medium text-slate-800 dark:text-slate-100"
                >
                  {{ c('MATRIX.TITLE') }}
                </span>
                <woot-button
                  size="small"
                  variant="smooth"
                  type="button"
                  :is-loading="matrixRunning"
                  @click="runMatrix"
                >
                  {{ c('MATRIX.RUN') }}
                </woot-button>
              </div>
              <p class="m-0 mt-1 text-xs text-slate-500">
                {{ c('MATRIX.HINT') }}
              </p>
              <template v-if="matrix">
                <p class="m-0 mt-2 text-xs font-medium">
                  {{
                    c('MATRIX.RESULT', { ok: matrixOk, total: matrix.length })
                  }}
                </p>
                <ul class="p-0 m-0 mt-1 text-xs list-none">
                  <li
                    v-for="(row, i) in matrix"
                    :key="i"
                    class="py-0.5"
                    :class="
                      row.ok
                        ? 'text-slate-600 dark:text-slate-300'
                        : 'text-red-600'
                    "
                  >
                    {{ matrixRow(row) }}
                  </li>
                </ul>
              </template>
            </div>
          </template>
        </form>

        <!-- En «Qué atiende» la ventana es toda para las áreas (se prueba con la matriz, abajo) -->
        <ReadyAgentChat
          v-show="!wide"
          :payload="payload"
          :agent-id="agent ? agent.id : null"
          :hint="c('TEST_HINT')"
        />
      </div>
      <div class="flex items-center justify-end gap-2 px-8 pb-6">
        <button
          v-if="!hasHandoff && form.name.trim()"
          type="button"
          class="mr-auto text-xs text-left text-red-600 hover:underline"
          @click="go('talk')"
        >
          {{ c('HANDOFF_MISSING') }}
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
