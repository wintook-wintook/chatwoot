// Reacomodo 2026-12-01 — la página de la organización en 5 pestañas por área (como el menú), cada una con sus
// sub-pestañas; Obligaciones solo con su capacidad.
import { shallowMount } from '@vue/test-utils';
import OrganizationDetail from '../OrganizationDetail.vue';

const ORGANIZATION = {
  id: 5,
  name: 'Abarrotes Luna',
  stage: 'customer',
  kind: 'company',
  contacts: [{ id: 1, name: 'Rosa' }],
  events: [],
};

const mountDetail = ({ capabilities = [], query = {} } = {}) => {
  const wrapper = shallowMount(OrganizationDetail, {
    methods: { fetch: vi.fn() }, // la organización se pone aquí
    mocks: {
      $t: (key, params) => (params ? `${key}:${params.count}` : key),
      $route: { params: { accountId: '1', organizationId: '5' }, query },
      $router: { replace: vi.fn(), push: vi.fn() },
      $store: {
        getters: {
          getCurrentUser: { accounts: [] },
          getCurrentAccountId: 1,
          'accounts/hasCapability': (_id, key) => capabilities.includes(key),
        },
      },
    },
    stubs: { WootTabs: true, WootTabsItem: true },
  });
  wrapper.vm.organization = ORGANIZATION;
  wrapper.vm.summary = { opportunities: [{ id: 1 }, { id: 2 }], quotes: [] };
  return wrapper;
};

describe('OrganizationDetail', () => {
  it('sin Obligaciones: 6 pestañas (con Archivos), Contactos primero con su número y luego Domicilios', async () => {
    const wrapper = mountDetail();
    await wrapper.vm.$nextTick();
    expect(wrapper.vm.tabs.map(t => t.key)).toEqual([
      'contacts',
      'addresses',
      'sales',
      'service',
      'files',
      'history',
    ]);
    expect(wrapper.vm.tabs[0].name).toBe('ORGANIZATIONS.CONTACTS:1');
    expect(wrapper.vm.activeTab).toBe('contacts');
  });

  it('Ventas abre en Oportunidades, con el número de cada parte', async () => {
    const wrapper = mountDetail({ query: { tab: 'sales' } });
    await wrapper.vm.$nextTick();
    expect(wrapper.vm.activeTab).toBe('opportunities');
    expect(wrapper.vm.subTabs.map(s => [s.key, s.count])).toEqual([
      ['opportunities', 2],
      ['quotes', 0],
      ['contracts', 0],
    ]);
  });

  it('con Obligaciones: su pestaña con sus tres partes; una liga a la parte abre su área', async () => {
    const wrapper = mountDetail({
      capabilities: ['obligations', 'client_payments', 'client_deadlines'],
      query: { tab: 'deadlines' },
    });
    await wrapper.vm.$nextTick();
    expect(wrapper.vm.tabs.map(t => t.key)).toContain('compliance');
    expect(wrapper.vm.activeGroup.key).toBe('compliance');
    expect(wrapper.vm.activeTab).toBe('deadlines');
    expect(wrapper.vm.subTabs.map(s => s.key)).toEqual([
      'obligations',
      'payments',
      'deadlines',
    ]);
  });
});
