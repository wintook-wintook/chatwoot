<!--
  2026-12-02 — texto de solo lectura (descripción de un evento o tarea agendada) con sus
  ligas clicables. Sin v-html: cada pedazo es texto o <a>, así no se cuela HTML.
-->
<script>
const URL_RE = /(https?:\/\/[^\s<>"']+|www\.[^\s<>"']+)/gi;
// Signos que suelen quedar pegados al final de una liga y no son parte de ella.
const TRAILING_RE = /[.,;:!?)\]]+$/;

export const linkParts = text => {
  const parts = [];
  const value = String(text || '');
  let last = 0;
  value.replace(URL_RE, (match, _url, offset) => {
    const trailing = (match.match(TRAILING_RE) || [''])[0];
    const url = trailing ? match.slice(0, -trailing.length) : match;
    if (offset > last) parts.push({ text: value.slice(last, offset) });
    parts.push({
      text: url,
      href: url.toLowerCase().startsWith('www.') ? `https://${url}` : url,
    });
    last = offset + url.length;
    return match;
  });
  if (last < value.length) parts.push({ text: value.slice(last) });
  return parts;
};

// Render en vez de <template>: así ningún espacio del molde se cuela en el texto.
export default {
  name: 'LinkifiedText',
  props: {
    text: { type: String, default: '' },
  },
  render(h) {
    const children = linkParts(this.text).map(part =>
      part.href
        ? h(
            'a',
            {
              attrs: {
                href: part.href,
                target: '_blank',
                rel: 'noopener noreferrer',
              },
              class: 'text-woot-600 underline dark:text-woot-300',
            },
            part.text
          )
        : part.text
    );
    return h(
      'p',
      {
        class: 'm-0 break-words whitespace-pre-wrap',
        attrs: { 'data-test': 'linkified-text' },
      },
      children
    );
  },
};
</script>
