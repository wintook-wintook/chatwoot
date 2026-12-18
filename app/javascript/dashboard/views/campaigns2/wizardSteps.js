// Campaña con IA — las pestañas de cada tipo y dónde se corrige cada punto de la revisión (Motor2Check).
// Las mismas para todos, como los Agentes listos; si el tipo persigue algo, la suya va antes de «Qué sabe» (2026-12-14).
import { RICH_KINDS } from './emailFiles';

const BEFORE = ['campaign', 'audience', 'messages'];
const AFTER = ['knows', 'talk', 'files', 'business', 'review'];

// La pestaña propia de cada tipo.
export const OWN_STEP = {
  offer: 'interest',
  appointments: 'interest',
  reactivate: 'interest',
  invite: 'confirm',
  renew: 'pay',
  survey: 'low',
};

export const KINDS = [
  'offer',
  'appointments',
  'invite',
  'reactivate',
  'renew',
  'survey',
  'communicate',
];

// Comunicar va sin «Imágenes y archivos» (por ahora, 2026-12-14): lo de su correo se pone en «Mensajes» y en WhatsApp va en
// el encabezado de la plantilla. Para regresarla, quitarlo de aquí y de Motor2::Config#attachments.
const HIDDEN = { communicate: ['files'] };

export const stepsOf = kind =>
  [...BEFORE, ...(OWN_STEP[kind] ? [OWN_STEP[kind]] : []), ...AFTER].filter(
    key => !(HIDDEN[kind] || []).includes(key)
  );

// En modo rápido no salen; en correo el flyer va adjunto y «Imágenes y archivos» se ve siempre, salvo en los tipos donde
// cada correo lleva los suyos en «Mensajes» (emailFiles.js).
const QUICK_HIDDEN = ['files', 'business'];
export const visibleSteps = (kind, { quick = false, isEmail = false } = {}) =>
  stepsOf(kind).filter(
    key =>
      !quick ||
      !QUICK_HIDDEN.includes(key) ||
      (key === 'files' && isEmail && !RICH_KINDS.includes(kind))
  );

// Los textos de cada tipo en campaigns2.json.
export const GUIDE_KEYS = {
  offer: 'OFFER_FLOW',
  appointments: 'APPT_FLOW',
  invite: 'INVITE',
  reactivate: 'REACT_FLOW',
  renew: 'RENEW_FLOW',
  survey: 'SURVEY_FLOW',
  communicate: 'COMMUNICATE_FLOW',
};

// Con cita, compra en línea o «ya pagó» no se elige a quién pasar en la pestaña propia: se elige en «Cómo platica».
export const picksPerson = (kind, goal) => {
  if (['offer', 'appointments', 'reactivate'].includes(kind))
    return ['appointment', 'external'].includes(goal);
  return kind !== 'renew' || goal !== 'relay';
};

// Lo que no está aquí no es de una pestaña (OpenAI, dominio…).
const FIX_STEPS = [
  ['campaign', /^(offer|validity|channel|list_inbox)$/],
  ['audience', /^(audience|list)$/],
  [
    'messages',
    /^(touch_|vars_|content|subject|bodies|repeats|reminders|last_call|seller_template)/,
  ],
  ['knows', /^facts$/],
  ['business', /^seller$/],
  ['files', /^file_/],
];
export const fixStepOf = (key, kind, goal) => {
  const own = OWN_STEP[kind] || 'knows';
  if (
    /^(keyword|links|appointment|email_choices|lead_questions|lead_opportunity)$/.test(
      key
    )
  )
    return own;
  if (key === 'relay') return picksPerson(kind, goal) ? 'talk' : own;
  const found = FIX_STEPS.find(([, pattern]) => pattern.test(key));
  return found ? found[0] : '';
};

// «Corregir» en Mensajes abre su sub-pestaña.
const FIX_TABS = [
  ['info', /^content/],
  ['last_call', /^last_call/],
  ['silent', /^seller_template/],
  ['reminders', /^reminders/],
];
export const fixTabOf = key => {
  const found = FIX_TABS.find(([, pattern]) => pattern.test(key));
  return found ? found[0] : '';
};
