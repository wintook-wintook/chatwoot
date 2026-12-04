// Catálogos › Condiciones generales — la ventana de alta/edición: grande, con pantalla completa y sin perder cambios.
import { shallowMount } from '@vue/test-utils';
import GeneralConditions from '../GeneralConditions.vue';
import GeneralConditionsAPI from 'dashboard/api/generalConditions';

vi.mock('dashboard/api/generalConditions', () => ({
  default: { list: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const mountPage = async () => {
  GeneralConditionsAPI.list.mockResolvedValue({
    data: { general_conditions: [], variables: ['cliente'], can_edit: true },
  });
  const wrapper = shallowMount(GeneralConditions, {
    mocks: { $t: x => x },
    stubs: { WootModal: true, WootButton: true, WootSidemenuIcon: true },
  });
  await wrapper.vm.$nextTick();
  return wrapper;
};

describe('GeneralConditions', () => {
  afterEach(() => vi.restoreAllMocks());

  it('abre grande, pasa a pantalla completa y el clic fuera no la cierra', async () => {
    const wrapper = await mountPage();
    wrapper.vm.edit(null);
    await wrapper.vm.$nextTick();
    const modal = wrapper.findComponent({ name: 'WootModal' });
    expect(modal.attributes()).toMatchObject({ size: 'large' });
    expect(modal.vm.$attrs).toMatchObject({ 'close-on-backdrop-click': false });

    wrapper.vm.fullscreen = true;
    await wrapper.vm.$nextTick();
    expect(modal.attributes('full-width')).toBe('true');
    expect(modal.attributes('size')).toBe('');
  });

  it('sin cambios cierra directo; con cambios pregunta y, si no confirma, se queda', async () => {
    const wrapper = await mountPage();
    const confirm = vi.spyOn(window, 'confirm');

    wrapper.vm.edit(null);
    wrapper.vm.closeForm();
    expect(confirm).not.toHaveBeenCalled();
    expect(wrapper.vm.form).toBeNull();

    wrapper.vm.edit(null);
    wrapper.vm.form.body = 'Garantía de un año';
    confirm.mockReturnValueOnce(false);
    wrapper.vm.closeForm();
    expect(wrapper.vm.form).not.toBeNull();

    wrapper.vm.fullscreen = true;
    confirm.mockReturnValueOnce(true);
    wrapper.vm.closeForm();
    expect(wrapper.vm.form).toBeNull();
    expect(wrapper.vm.fullscreen).toBe(false);
  });
});
