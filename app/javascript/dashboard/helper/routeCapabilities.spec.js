import { capabilityOffRoute, needsAccount } from './routeCapabilities';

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

  // Módulo «Agentes de IA» (2026-12-15): sin él, las pantallas de agentes avisan; campañas y Dali no.
  it('sin el módulo Agentes de IA, las pantallas de agentes avisan y las campañas no', () => {
    const off = (accountId, key) => key !== 'ai_agents';
    ['ready_agents', 'contact_trackings_agents', 'motor2_agent'].forEach(
      name => {
        expect(capabilityOffRoute(to(name), off)).toEqual({
          name: 'capability_off',
          params: { accountId: 7 },
          query: { capability: 'ai_agents' },
        });
      }
    );
    expect(
      capabilityOffRoute(to('contact_trackings_campaigns'), off)
    ).toBeNull();
  });

  // 2026-12-15: liga en frío (la cuenta aún no se carga): hay que traerla antes de decidir.
  it('pide la cuenta antes de decidir si la pantalla es de una capacidad y aún no se carga', () => {
    expect(needsAccount(to('ready_agents'), () => ({}))).toBe(true);
    expect(needsAccount(to('ready_agents'), () => ({ capabilities: [] }))).toBe(
      false
    );
    expect(needsAccount(to('contacts_dashboard'), () => ({}))).toBe(false);
  });
});
