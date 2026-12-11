import { shallowMount } from '@vue/test-utils';
import ContactAPI from 'dashboard/api/contacts';
import ContactRelatedOrganizations from './ContactRelatedOrganizations.vue';

// 2026-12-09: «También trabaja con» en la página del contacto.
vi.mock('dashboard/api/contacts', () => ({
  default: { addOrganizationLink: vi.fn(), removeOrganizationLink: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const flushPromises = () =>
  new Promise(resolve => {
    setTimeout(resolve);
  });

const mountRelated = related =>
  shallowMount(ContactRelatedOrganizations, {
    propsData: { contact: { id: 7, related_organizations: related } },
    mocks: {
      $t: key => key,
      $store: { dispatch: vi.fn() },
      $route: { params: { accountId: 1 } },
    },
  });

describe('ContactRelatedOrganizations', () => {
  it('enseña las organizaciones con su papel', () => {
    const wrapper = mountRelated([
      { id: 9, organization_id: 2, name: 'Beta', role: 'contadora' },
    ]);
    const row = wrapper.find('[data-test="related-organization"]');
    expect(row.text()).toContain('Beta');
    expect(row.find('input').element.value).toBe('contadora');
  });

  it('agrega una con su papel', async () => {
    ContactAPI.addOrganizationLink.mockResolvedValue({
      data: {
        related_organizations: [
          { id: 10, organization_id: 3, name: 'Gama', role: 'compras' },
        ],
      },
    });
    const wrapper = mountRelated([]);
    await wrapper.find('[data-test="related-start"]').trigger('click');
    wrapper.setData({ pick: { id: 3, name: 'Gama' }, role: 'compras' });
    await wrapper.vm.add();
    await flushPromises();
    expect(ContactAPI.addOrganizationLink).toHaveBeenCalledWith(
      7,
      3,
      'compras'
    );
    expect(wrapper.findAll('[data-test="related-organization"]').length).toBe(
      1
    );
  });
});
