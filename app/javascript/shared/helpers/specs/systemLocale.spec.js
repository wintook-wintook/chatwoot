import { systemLocale } from '../systemLocale';

describe('systemLocale', () => {
  it('sistema en inglés (cualquier región) → en', () => {
    expect(systemLocale({ languages: ['en-US', 'es-MX'] })).toBe('en');
    expect(systemLocale({ language: 'en-GB' })).toBe('en');
  });

  it('sistema en español → es', () => {
    expect(systemLocale({ languages: ['es-MX'], language: 'es-MX' })).toBe(
      'es'
    );
  });

  it('otro idioma o sin dato → es', () => {
    expect(systemLocale({ languages: ['fr-FR'] })).toBe('es');
    expect(systemLocale({})).toBe('es');
  });
});
