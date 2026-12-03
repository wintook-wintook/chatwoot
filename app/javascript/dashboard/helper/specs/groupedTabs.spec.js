// Pestañas por área (2026-12-01): la ficha del contacto y la de la organización.
import {
  visibleGroups,
  activeGroupFor,
  activeTabFor,
  queryFor,
} from '../groupedTabs';

// Las del contacto.
const CONTACT = [
  { key: 'summary', subs: [] },
  { key: 'conversations', subs: [] },
  { key: 'sales', subs: ['quotes', 'contracts', 'events'] },
  { key: 'service', subs: ['cases', 'assets', 'tasks'] },
  { key: 'notes', subs: [] },
];
const CASE_TABS = ['cases', 'quotes', 'tasks', 'assets'];

describe('groupedTabs', () => {
  it('sin casos: Ventas solo con Contratos y Eventos, y Servicio no sale', () => {
    const groups = visibleGroups(CONTACT, key => !CASE_TABS.includes(key));
    expect(groups.map(g => g.key)).toEqual([
      'summary',
      'conversations',
      'sales',
      'notes',
    ]);
    expect(groups[2].subs).toEqual(['contracts', 'events']);
  });

  it('abre en la primera; ?tab=área abre su primera parte; ?sub= la elegida', () => {
    expect(activeTabFor(activeGroupFor(CONTACT, {}))).toBe('summary');
    const query = { tab: 'service' };
    expect(activeTabFor(activeGroupFor(CONTACT, query), query)).toBe('cases');
    const withSub = { tab: 'service', sub: 'tasks' };
    expect(activeTabFor(activeGroupFor(CONTACT, withSub), withSub)).toBe(
      'tasks'
    );
  });

  it('una liga de antes (?tab=quotes) abre Ventas › Cotizaciones', () => {
    const query = { tab: 'quotes' };
    const group = activeGroupFor(CONTACT, query);
    expect(group.key).toBe('sales');
    expect(activeTabFor(group, query)).toBe('quotes');
  });

  it('abrir una parte pone su área; abrir un área quita la parte de antes', () => {
    expect(queryFor(CONTACT, 'cases', { x: 1 })).toEqual({
      x: 1,
      tab: 'service',
      sub: 'cases',
    });
    expect(queryFor(CONTACT, 'notes', { tab: 'sales', sub: 'quotes' })).toEqual(
      { tab: 'notes' }
    );
  });
});
