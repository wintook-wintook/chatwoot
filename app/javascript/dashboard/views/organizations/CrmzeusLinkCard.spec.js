import { shallowMount } from '@vue/test-utils';
import OrganizationsAPI from 'dashboard/api/organizations';
import { useAlert } from 'dashboard/composables';
import CrmzeusLinkCard from './CrmzeusLinkCard.vue';

vi.mock('dashboard/api/organizations', () => ({
  default: { syncCrmzeus: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const flushPromises = () =>
  new Promise(resolve => {
    setTimeout(resolve);
  });

const montar = (crmzeus, { stage = 'customer', canEdit = true } = {}) =>
  shallowMount(CrmzeusLinkCard, {
    propsData: { organization: { id: 79, stage, crmzeus }, canEdit },
    mocks: {
      $t: (clave, args) => (args ? `${clave} ${JSON.stringify(args)}` : clave),
    },
    stubs: { 'woot-button': { template: '<button><slot /></button>' } },
  });

describe('CrmzeusLinkCard', () => {
  beforeEach(() => vi.clearAllMocks());

  it('muestra la liga y el último envío, sin «Reintentar»', () => {
    const wrapper = montar({
      crmzeus_id: 15883,
      crmzeus_synced_at: '2026-12-16T18:00:00Z',
      crmzeus_error: null,
    });
    expect(wrapper.find('[data-test="crmzeus-linked"]').text()).toContain(
      '15883'
    );
    expect(wrapper.find('[data-test="crmzeus-synced-at"]').exists()).toBe(true);
    expect(wrapper.find('[data-test="crmzeus-error"]').exists()).toBe(false);
  });

  it('con error muestra el mensaje y «Reintentar»', () => {
    const wrapper = montar({ crmzeus_id: null, crmzeus_error: 'RFC inválido' });
    expect(wrapper.find('[data-test="crmzeus-unlinked"]').exists()).toBe(true);
    expect(wrapper.find('[data-test="crmzeus-error"]').text()).toContain(
      'RFC inválido'
    );
    expect(wrapper.find('[data-test="crmzeus-retry"]').exists()).toBe(true);
  });

  it('sin permiso de editar no hay «Reintentar»; el prospecto sí lo tiene (2026-12-19)', () => {
    const error = { crmzeus_id: 1, crmzeus_error: 'x' };
    expect(
      montar(error, { canEdit: false })
        .find('[data-test="crmzeus-retry"]')
        .exists()
    ).toBe(false);
    expect(
      montar(error, { stage: 'prospect' })
        .find('[data-test="crmzeus-retry"]')
        .exists()
    ).toBe(true);
  });

  it('«Reintentar» bien: avisa y emite la liga nueva', async () => {
    const crmzeus = { crmzeus_id: 15883, crmzeus_error: null };
    OrganizationsAPI.syncCrmzeus.mockResolvedValue({
      data: { synced: true, key: 'CLI248', crmzeus },
    });
    const wrapper = montar({ crmzeus_id: 15883, crmzeus_error: 'x' });
    await wrapper.vm.retry();
    await flushPromises();
    expect(OrganizationsAPI.syncCrmzeus).toHaveBeenCalledWith(79);
    expect(wrapper.emitted('synced')[0][0]).toEqual({ key: 'CLI248', crmzeus });
    expect(useAlert).toHaveBeenCalledWith('ORGANIZATIONS.CRMZEUS.RETRIED');
  });

  it('«Reintentar» rechazado: emite el error nuevo y muestra el mensaje', async () => {
    const crmzeus = { crmzeus_id: null, crmzeus_error: 'Otro error' };
    OrganizationsAPI.syncCrmzeus.mockRejectedValue({
      response: { data: { error: 'No lo aceptó: Otro error', crmzeus } },
    });
    const wrapper = montar({ crmzeus_id: null, crmzeus_error: 'x' });
    await wrapper.vm.retry();
    await flushPromises();
    expect(wrapper.emitted('synced')[0][0].crmzeus).toEqual(crmzeus);
    expect(useAlert).toHaveBeenCalledWith('No lo aceptó: Otro error');
  });
});
