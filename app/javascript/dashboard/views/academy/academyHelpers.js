// Academia Kontrolya — lo que calcula «Mi capacitación» con lo que manda el servidor.

// El primer módulo que no está terminado (el que «Sigue»); null si ya terminó todos.
export const nextModuleKey = modules => {
  const pending = (modules || []).find(mod => mod.status !== 'done');
  return pending ? pending.key : null;
};

export const percent = (done, total) =>
  total ? Math.round((Number(done) / Number(total)) * 100) : 0;

// Por qué no se puede hacer todavía (clave de ACADEMY.*), o null. `needs` lo manda el
// servidor: practice_contact (falta el Cliente de práctica) o practice_case (falta su caso).
export const stepBlockedKey = step => {
  if (!step || !step.blocked || step.status === 'done') return null;
  return step.needs === 'practice_case' ? 'BLOCKED_CASE' : 'BLOCKED';
};

// La etiqueta del tipo de paso (clave de ACADEMY.*): lección, ejercicio, o el nivel de un
// paso de configuración (indispensable / recomendado / cuando estés listo).
export const stepTypeKey = step => {
  if (step.kind === 'lesson') return 'LESSON';
  if (step.kind === 'setup') return `LEVEL.${step.level || 'recommended'}`;
  return 'EXERCISE';
};

// ¿Algún módulo se hace con el Cliente de práctica? (si no, no se muestra su tarjeta).
export const usesPractice = modules =>
  (modules || []).some(mod =>
    mod.steps.some(step => step.needs || step.key === 'practica')
  );

// Pestañas (2026-12-04): «Bienvenida» (módulos con tab welcome) y «Mi capacitación» (los demás).
export const WELCOME = 'welcome';
export const TRAINING = 'training';
export const NEWS = 'news'; // 2026-12-16: «Novedades» (las lecciones con news:, Academy::News)

export const modulesOf = (modules, tab) =>
  (modules || []).filter(mod => (mod.tab || TRAINING) === tab);

// Con qué pestaña abre: «Mi capacitación»; «Bienvenida» solo si la liga lo pide (?tab=welcome: la
// primera vez en una cuenta nueva) y el usuario tiene módulos de ahí; «Novedades» con ?tab=news (el megáfono).
export const defaultTab = (modules, asked) => {
  if (asked === NEWS) return NEWS;
  return asked === WELCOME && modulesOf(modules, WELCOME).length
    ? WELCOME
    : TRAINING;
};

// Novedades: las de una versión según el filtro («unseen»: solo las que no ha visto).
export const newsItems = (version, filter) =>
  ((version && version.items) || []).filter(
    item => filter !== 'unseen' || !item.seen
  );

// Las versiones que se pintan: con «Sin ver», solo las que tienen algo sin ver.
export const newsVersions = (news, filter) =>
  ((news && news.versions) || []).filter(
    version => filter !== 'unseen' || newsItems(version, filter).length
  );

// Las tarjetas de «Cómo funciona Kontrolya»: la clave del texto y la guía de Dali que abre «Ver más».
export const HOW_CARDS = [
  { key: 'conversaciones', icon: 'chat', guide: 'conversaciones' },
  { key: 'clientes', icon: 'people', guide: 'clientes' },
  { key: 'casos', icon: 'briefcase', guide: 'casos' },
  { key: 'agenda', icon: 'calendar', guide: 'agenda' },
  { key: 'cotizaciones', icon: 'document', guide: 'cotizaciones' },
];

// La primera vez que alguien entra a una cuenta nueva (creada hace 14 días o menos) se le lleva a
// Mi capacitación › Bienvenida, una sola vez (ui_settings.welcome_seen).
export const WELCOME_DAYS = 14;
export const shouldShowWelcome = ({ uiSettings, account, now }) => {
  if (!account || !account.created_at) return false;
  if ((uiSettings || {}).welcome_seen) return false;
  const created = new Date(account.created_at).getTime();
  const today = (now || new Date()).getTime();
  return today - created <= WELCOME_DAYS * 24 * 60 * 60 * 1000;
};

// 2026-12-16: las rutas de «Mi capacitación», en orden. Sale el título de la ruta antes de su primer módulo.
export const GROUPS = ['basics', 'area', 'modules', 'admin'];
export const groupStarts = (modules, index) =>
  index === 0 ||
  (modules[index].group || 'basics') !== (modules[index - 1].group || 'basics');
