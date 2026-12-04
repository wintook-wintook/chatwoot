// Idioma de una cuenta nueva (2026-12-04): el del sistema operativo (Mac o Windows), que el
// navegador expone en navigator.languages / navigator.language. Inglés → 'en'; cualquier otro
// idioma o si no se puede leer → 'es'.
export const systemLocale = (nav = window.navigator) => {
  const first = (nav?.languages && nav.languages[0]) || nav?.language || '';
  return first.toLowerCase().startsWith('en') ? 'en' : 'es';
};

export default systemLocale;
