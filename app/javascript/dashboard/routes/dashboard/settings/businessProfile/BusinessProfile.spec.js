import { sectorBrings } from './BusinessProfile.vue';

// Ajustes › Tu empresa: al elegir un sector se ve lo que trae (lo que suma), nunca lo que se oculta.
describe('sectorBrings', () => {
  const caps = [
    { key: 'quotes', role: 'general', on: true },
    { key: 'equipment', role: null, on: false },
    { key: 'field', role: null, on: true },
    { key: 'projects', role: null, on: false, locked: true },
    { key: 'obligations', role: 'base', on: true },
  ];
  const s1 = {
    capabilities: {
      equipment: 'base',
      field: 'optional',
      projects: 'available',
    },
  };

  it('lista las base y opcionales del sector, marca lo que se suma y deja fuera generales y bloqueadas', () => {
    expect(sectorBrings(caps, s1)).toEqual([
      expect.objectContaining({
        key: 'equipment',
        sectorRole: 'base',
        isNew: true,
      }),
      expect.objectContaining({
        key: 'field',
        sectorRole: 'optional',
        isNew: false,
      }),
    ]);
  });

  it('General no lista nada (trae todo prendido)', () => {
    expect(sectorBrings(caps, { all: true })).toEqual([]);
    expect(sectorBrings(caps, null)).toEqual([]);
  });
});
