// «Así le llega» de los mensajes finales de los agentes listos, con un cliente de ejemplo (Pedro, atendido por Ana).
// Hace lo mismo que Motor2::Functions::ProspectClosing con los datos reales: llena las variables y la frase con una
// variable que no aplica (sin cita, sin folio) no sale.
const TAG = /\{\{\s*(\w+)\s*\}\}/g;

export const CLOSING_VARS = [
  'contacto',
  'agente',
  'asesor',
  'cuando',
  'cita',
  'folio',
];

export const closingVarsText = (vars = CLOSING_VARS) =>
  vars.map(v => `{{${v}}}`).join(' ');

export default function closingPreview(
  text,
  { agent = '', cita = '', folio = '' } = {}
) {
  const value = (text || '').trim();
  if (!value) return '';
  const values = {
    contacto: 'Pedro',
    agente: agent.trim() || 'el asistente',
    asesor: 'Ana',
    cuando: 'en un momento',
    cita,
    folio,
  };
  return value
    .split(/(?<=[.!?])\s+/)
    .filter(sentence =>
      (sentence.match(TAG) || []).every(
        tag => values[tag.replace(/[{}\s]/g, '').toLowerCase()]
      )
    )
    .map(sentence =>
      sentence.replace(TAG, (_, name) => values[name.toLowerCase()] || '')
    )
    .join(' ');
}
