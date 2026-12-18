import { proposeSellerLinks } from './crmHelpers';

describe('proposeSellerLinks', () => {
  const users = [
    { id: 1, name: 'José Pérez' },
    { id: 2, name: 'Laura' },
    { id: 3, name: 'Ana' },
    { id: 4, name: 'ana' },
  ];

  it('empata sin mayúsculas, acentos ni espacios de más, y respeta lo ya elegido', () => {
    const sellers = [
      { erp_id: '7', name: 'JOSE  PEREZ ' },
      { erp_id: '8', name: 'Otro' },
    ];
    expect(proposeSellerLinks(sellers, users, { 7: null, 8: 2 })).toEqual({
      7: 1,
      8: 2,
    });
  });

  it('no adivina si el nombre se repite o el usuario ya está tomado', () => {
    const sellers = [
      { erp_id: '1', name: 'Ana' },
      { erp_id: '2', name: 'Laura' },
      { erp_id: '3', name: 'Otro' },
      { erp_id: '4', name: '' },
    ];
    const links = { 1: null, 2: null, 3: 2, 4: null };
    expect(proposeSellerLinks(sellers, users, links)).toEqual(links);
  });
});
