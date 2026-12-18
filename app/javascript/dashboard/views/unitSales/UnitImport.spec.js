// Inventario de unidades › Importar: primero se revisa qué es cada columna y luego se guarda.
import { shallowMount } from '@vue/test-utils';
import InventoryUnitsAPI from 'dashboard/api/inventoryUnits';
import UnitImport from './UnitImport.vue';

vi.mock('dashboard/api/inventoryUnits', () => ({
  default: { importFile: vi.fn(), exportXlsx: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const preview = {
  created: 2,
  updated: 0,
  skipped: 1,
  errors: [],
  warnings: [],
  targets: [
    { key: 'f:body', label: 'Tipo' },
    { key: 'f:model', label: 'Submarca' },
  ],
  columns: [
    { index: 0, header: 'TIPO', samples: ['Escape'], target: 'f:body' },
    { index: 3, header: 'LINEA', samples: ['x'], target: 'f:model' },
  ],
};
const flush = () =>
  new Promise(r => {
    setTimeout(r);
  });
const mountWith = async () => {
  const wrapper = shallowMount(UnitImport, {
    propsData: { types: [{ id: 1, plural_name: 'Autos' }], canEdit: true },
    mocks: { $t: (k, p) => `${k}${p ? JSON.stringify(p) : ''}` },
    stubs: {
      WootModal: { template: '<div><slot /></div>' },
      WootModalHeader: true,
      WootButton: true,
    },
  });
  wrapper.vm.pick({ target: { files: ['autos.xlsx'] } });
  await flush();
  return wrapper;
};

describe('UnitImport', () => {
  beforeEach(() => {
    InventoryUnitsAPI.importFile.mockReset();
    InventoryUnitsAPI.importFile.mockResolvedValue({ data: preview });
  });

  it('al elegir el archivo solo lo revisa; guarda hasta que pulsa Importar', async () => {
    const wrapper = await mountWith();
    expect(InventoryUnitsAPI.importFile).toHaveBeenCalledTimes(1);
    expect(InventoryUnitsAPI.importFile.mock.calls[0][2].preview).toBe(true);
    expect(wrapper.find('[data-test=unit-summary]').text()).toContain(
      '"created":2'
    );
    expect(wrapper.emitted('imported')).toBeUndefined();
    await wrapper.vm.run();
    expect(
      InventoryUnitsAPI.importFile.mock.calls[1][2].preview
    ).toBeUndefined();
    expect(wrapper.emitted('imported')).toHaveLength(1);
  });

  it('al cambiar una columna, el destino se le quita a la que lo tenía y se vuelve a revisar', async () => {
    const wrapper = await mountWith();
    await wrapper.find('[data-test=unit-target-0]').setValue('f:model');
    expect(InventoryUnitsAPI.importFile.mock.calls[1][2]).toEqual({
      mapping: { 0: 'f:model' },
      preview: true,
    });
  });

  it('si no se pudo leer, dice por qué y no deja importar', async () => {
    InventoryUnitsAPI.importFile.mockRejectedValue({
      response: { data: { error: 'No reconocí ninguna columna.' } },
    });
    const wrapper = await mountWith();
    expect(wrapper.find('[data-test=unit-error]').text()).toContain(
      'No reconocí'
    );
    expect(wrapper.find('[data-test=unit-run]').exists()).toBe(false);
  });
});
