// Catálogos › Condiciones de venta — una opción con dos pestañas; la pestaña va en la dirección.
import { shallowMount } from '@vue/test-utils';
import SalesConditions from '../SalesConditions.vue';

const mountPage = query => {
  const router = { replace: vi.fn() };
  const wrapper = shallowMount(SalesConditions, {
    mocks: { $t: x => x, $route: { query }, $router: router },
    stubs: { WootTabs: true, WootTabsItem: true, WootSidemenuIcon: true },
  });
  return { wrapper, router };
};

describe('SalesConditions', () => {
  it('abre en Condiciones de pago y cambia a Condiciones generales con ?tab=general', () => {
    const { wrapper, router } = mountPage({});
    expect(
      wrapper.findComponent({ name: 'PaymentTerms' }).props('embedded')
    ).toBe(true);
    expect(wrapper.findComponent({ name: 'GeneralConditions' }).exists()).toBe(
      false
    );

    wrapper.vm.select(1);
    expect(router.replace).toHaveBeenCalledWith({ query: { tab: 'general' } });
  });

  it('con ?tab=general muestra Condiciones generales; volver a la primera quita la pestaña del link', () => {
    const { wrapper, router } = mountPage({ tab: 'general' });
    expect(
      wrapper.findComponent({ name: 'GeneralConditions' }).props('embedded')
    ).toBe(true);
    wrapper.vm.select(0);
    expect(router.replace).toHaveBeenCalledWith({ query: { tab: undefined } });
  });
});
