import SecondaryNavItem from '../SecondaryNavItem.vue';

// Conversaciones: «Todas las conversaciones» y «Agentes IA» abren la misma pantalla y solo cambia
// ?ai_agent=with; cada una se marca solo con el suyo.
describe('SecondaryNavItem › isOtherFilter', () => {
  const { isOtherFilter } = SecondaryNavItem.computed;
  const all = { toStateName: 'home', label: 'ALL_CONVERSATIONS' };
  const ai = {
    toStateName: 'home',
    label: 'AI_AGENTS_CONVERSATIONS',
    activeQuery: { ai_agent: 'with' },
  };
  const at = (menuItem, query) =>
    isOtherFilter.call({ menuItem, $route: { query } });

  it('sin filtro: se marca «Todas», no «Agentes IA»', () => {
    expect(at(all, {})).toBe(false);
    expect(at(ai, {})).toBe(true);
  });

  it('con ?ai_agent=with: se marca «Agentes IA», no «Todas»', () => {
    expect(at(all, { ai_agent: 'with' })).toBe(true);
    expect(at(ai, { ai_agent: 'with' })).toBe(false);
  });

  it('no afecta a las demás opciones', () => {
    expect(
      at({ toStateName: 'contacts_dashboard' }, { ai_agent: 'with' })
    ).toBe(false);
  });
});
