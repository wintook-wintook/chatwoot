import { shallowMount } from '@vue/test-utils';
import OrganizationContactFields from './OrganizationContactFields.vue';

// 2026-12-09: un contacto en varias organizaciones.
vi.mock('dashboard/api/organizations', () => ({ default: { find: vi.fn() } }));

const laura = {
  id: 7,
  name: 'Laura',
  organization_id: 1,
  organization: { id: 1, name: 'Acme' },
  organization_ids: [1, 2],
  related_organizations: [
    { id: 9, organization_id: 2, name: 'Beta', role: 'contadora' },
  ],
};

const mountFields = (value, organization) =>
  shallowMount(OrganizationContactFields, {
    propsData: { value, organization },
    mocks: { $t: key => key },
  });

describe('OrganizationContactFields · varias organizaciones', () => {
  it('elegir una organización con la que también trabaja no quita al contacto', () => {
    const wrapper = mountFields(laura, { id: 1, name: 'Acme' });
    wrapper.vm.chooseOrganization({ id: 2, name: 'Beta' });
    expect(wrapper.emitted('input')).toBeUndefined();
    wrapper.vm.chooseOrganization({ id: 3, name: 'Gama' });
    expect(wrapper.emitted('input')[0]).toEqual([null]);
  });

  it('enseña sus otras organizaciones para cambiar con un clic', async () => {
    const wrapper = mountFields(laura, { id: 1, name: 'Acme' });
    const other = wrapper.find('[data-test="other-organizations"]');
    expect(other.text()).toContain('Beta (contadora)');
    await other.find('button').trigger('click');
    expect(wrapper.emitted('update:organization')[0]).toEqual([
      { id: 2, name: 'Beta' },
    ]);
  });

  it('con una sola organización no enseña nada', () => {
    const wrapper = mountFields(
      { ...laura, related_organizations: [], organization_ids: [1] },
      { id: 1, name: 'Acme' }
    );
    expect(wrapper.find('[data-test="other-organizations"]').exists()).toBe(
      false
    );
  });
});
