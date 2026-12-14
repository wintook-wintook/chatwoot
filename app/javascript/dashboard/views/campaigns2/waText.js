// Un mensaje como se ve en WhatsApp: respeta los renglones y pone *negritas* y _cursivas_ (chat de prueba, Casos, simular y
// la vista «Así le llega»). Uso: <WaText :text="…" />
const MARKS = /(\*[^*\n]+\*|(?<![\w])_[^_\n]+_(?![\w]))/g;
const TAGS = { '*': 'strong', _: 'em' };

export const waParts = text =>
  String(text || '')
    .split(MARKS)
    .filter(Boolean)
    .map(part => {
      const tag = part.length > 2 && part.at(-1) === part[0] && TAGS[part[0]];
      return tag ? { tag, text: part.slice(1, -1) } : { text: part };
    });

export default {
  name: 'WaText',
  functional: true,
  props: { text: { type: String, default: '' } },
  render(h, { props, data }) {
    return h(
      'span',
      { ...data, staticClass: 'whitespace-pre-line' },
      waParts(props.text).map(p => (p.tag ? h(p.tag, p.text) : p.text))
    );
  },
};
