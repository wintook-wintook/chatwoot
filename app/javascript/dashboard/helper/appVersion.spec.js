import { loadedPack, isNewVersion } from './appVersion';

// Versión nueva de la aplicación: Dali y Mi ruta avisan si el servidor ya sirve otro archivo compilado.
describe('appVersion', () => {
  it('toma el archivo de la aplicación que cargó la página', () => {
    const doc = {
      scripts: [
        { src: 'https://x.com/packs/js/runtime-1.js' },
        { src: 'https://x.com/packs/js/application-abc123.js' },
      ],
    };
    expect(loadedPack(doc)).toBe('/packs/js/application-abc123.js');
    expect(loadedPack({ scripts: [] })).toBeNull();
  });

  it('solo hay versión nueva si los dos se conocen y son distintos', () => {
    expect(
      isNewVersion('/packs/js/application-a.js', '/packs/js/application-b.js')
    ).toBe(true);
    expect(
      isNewVersion('/packs/js/application-a.js', '/packs/js/application-a.js')
    ).toBe(false);
    expect(isNewVersion(null, '/packs/js/application-b.js')).toBe(false);
    expect(isNewVersion('/packs/js/application-a.js', null)).toBe(false);
  });
});
