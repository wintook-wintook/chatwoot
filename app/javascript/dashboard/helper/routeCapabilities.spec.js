import { capabilityOffRoute } from './routeCapabilities';

// Plan-Organizador-Sectores §8 — entrar por liga a una capacidad apagada.
describe('capabilityOffRoute', () => {
  const to = name => ({ name, params: { accountId: '7' } });

  it('lleva a «Esta parte está apagada» si la capacidad está apagada', () => {
    expect(
      capabilityOffRoute(to('gestorTickets_dispatch'), () => false)
    ).toEqual({
      name: 'capability_off',
      params: { accountId: 7 },
      query: { capability: 'field' },
    });
  });

  it('deja pasar si está prendida o si la pantalla no es de una capacidad', () => {
    expect(
      capabilityOffRoute(to('gestorTickets_dispatch'), () => true)
    ).toBeNull();
    expect(
      capabilityOffRoute(to('contacts_dashboard'), () => false)
    ).toBeNull();
    // «Mis visitas» abre sin «Trabajo en campo» (las visitas del vendedor); la orden de trabajo no.
    expect(capabilityOffRoute(to('field_route'), () => false)).toBeNull();
    expect(capabilityOffRoute(to('field_visit'), () => false)).not.toBeNull();
  });
});
