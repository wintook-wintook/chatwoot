// 2026-12-17 — «Recibir equipo» sin taller activo o sin tipos de equipo avisa qué falta; la liga solo a quien puede agregarlos.
import { shallowMount } from '@vue/test-utils';
import Reception from './Reception.vue';
import EquipmentTypesAPI from 'dashboard/api/equipmentTypes';
import WorkshopAPI from 'dashboard/api/workshop';

vi.mock('dashboard/api/equipmentTypes', () => ({ default: { list: vi.fn() } }));
vi.mock('dashboard/api/workshop', () => ({
  default: { lookup: vi.fn(), receive: vi.fn() },
}));

const vehicle = {
  id: 7,
  name: 'Vehículo',
  active: true,
  identifier_label: 'Placas',
  technician_label: 'Mecánico',
  fields: [],
  intake_items: [],
};

const mountWith = async data => {
  EquipmentTypesAPI.list.mockResolvedValue({
    data: {
      workshop: { name: 'Servicio en taller' },
      equipment_types: [vehicle],
      can_edit: true,
      ...data,
    },
  });
  const wrapper = shallowMount(Reception, {
    mocks: {
      $t: x => x,
      $store: { dispatch: vi.fn(), getters: { 'agents/getAgents': [] } },
    },
    stubs: {
      RouterLink: { template: '<a class="link"><slot /></a>' },
      WootButton: true,
      WootLoadingState: true,
    },
  });
  await new Promise(resolve => {
    setTimeout(resolve);
  });
  return wrapper;
};

describe('Reception', () => {
  it('sin tipos de equipo no sale el formulario; con permiso trae la liga', async () => {
    const wrapper = await mountWith({ equipment_types: [] });
    const notice = wrapper.find('[data-test="missing"]');
    expect(notice.text()).toContain('NO_TYPES.EDITOR');
    expect(notice.find('.link').exists()).toBe(true);
    expect(wrapper.find('form').exists()).toBe(false);
  });

  it('sin permiso pide avisar a un administrador, sin liga', async () => {
    const wrapper = await mountWith({ equipment_types: [], can_edit: false });
    const notice = wrapper.find('[data-test="missing"]');
    expect(notice.text()).toContain('NO_TYPES.OTHERS');
    expect(notice.find('.link').exists()).toBe(false);
  });

  it('primero pide activar el taller', async () => {
    const wrapper = await mountWith({ workshop: null, equipment_types: [] });
    expect(wrapper.find('[data-test="missing"]').text()).toContain(
      'NO_WORKSHOP.EDITOR'
    );
  });

  it('a un equipo registrado sin tipo se le pide y se manda', async () => {
    const wrapper = await mountWith({
      equipment_types: [vehicle, { ...vehicle, id: 8, name: 'Montacargas' }],
    });
    WorkshopAPI.lookup.mockResolvedValue({
      data: {
        customer_asset: { id: 3, equipment_type_id: null, contact_id: 5 },
      },
    });
    await wrapper.setData({ identifier: 'XYZ-9' });
    await wrapper.vm.find();
    await wrapper.vm.$nextTick();
    expect(wrapper.find('[data-test="pick-type"]').exists()).toBe(true);
    expect(wrapper.vm.canSubmit).toBe(false);
    await wrapper.setData({
      asset: { ...wrapper.vm.asset, equipment_type_id: 8 },
    });
    expect(wrapper.vm.canSubmit).toBe(true);
    expect(wrapper.vm.formData().get('asset')).toBe('{"equipment_type_id":8}');
  });
});
