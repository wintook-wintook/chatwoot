import { distributorBlocked, isDistributor } from '../accessHelper';

// Rol «Distribuidor» (2026-12-03): lo que no abre (Catálogos, embudo, viáticos, cobranza, contratos, Mi negocio…).
describe('distribuidor', () => {
  const distributor = { role: 'distributor', areas: {}, actions: {} };
  const seller = { role: 'seller', areas: {}, actions: {} };

  it('reconoce el rol', () => {
    expect(isDistributor(distributor)).toBe(true);
    expect(isDistributor(seller)).toBe(false);
    expect(isDistributor(null)).toBe(false);
  });

  it('no abre catálogos ni lo que no está en su lista; el vendedor sí', () => {
    [
      'gestorTickets_catalog',
      'product_catalogs',
      'kanban_dashboard',
      'contracts_list',
      'gestorTickets_business_summary',
    ].forEach(name => {
      expect(distributorBlocked(distributor, name)).toBe(true);
      expect(distributorBlocked(seller, name)).toBe(false);
    });
    expect(distributorBlocked(distributor, 'gestorTickets_quotes')).toBe(false);
    expect(distributorBlocked(distributor, 'organizations_list')).toBe(false);
  });
});
