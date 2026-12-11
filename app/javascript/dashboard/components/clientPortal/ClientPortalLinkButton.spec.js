import { shallowMount } from '@vue/test-utils';
import ClientPortalLinksAPI from 'dashboard/api/clientPortalLinks';
import ClientPortalLinkButton from './ClientPortalLinkButton.vue';

// 2026-12-09: el portal del cliente como botón arriba (en lugar del cuadro).
vi.mock('dashboard/api/clientPortalLinks', () => ({
  default: { show: vi.fn(), create: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('shared/helpers/clipboard', () => ({ copyTextToClipboard: vi.fn() }));

const flushPromises = () =>
  new Promise(resolve => {
    setTimeout(resolve);
  });

const mountButton = async link => {
  ClientPortalLinksAPI.show.mockResolvedValue({ data: { link } });
  const wrapper = shallowMount(ClientPortalLinkButton, {
    propsData: { owner: { contact_id: 7 } },
    mocks: { $t: key => key },
    directives: { onClickaway: {} },
    stubs: {
      'woot-button': {
        template: '<button @click="$emit(\'click\')"><slot /></button>',
      },
    },
  });
  await flushPromises();
  return wrapper;
};

describe('ClientPortalLinkButton', () => {
  it('con enlace: el menú copia, abre, renueva y desactiva', async () => {
    const wrapper = await mountButton({ url: 'https://x/cliente/abc' });
    await wrapper.find('button').trigger('click');
    const menu = wrapper.find('[data-test="portal-menu"]');
    expect(menu.text()).toContain('CLIENT_PORTAL_LINK.COPY');
    expect(menu.text()).toContain('CLIENT_PORTAL_LINK.DISABLE');
  });

  it('sin enlace: lo crea desde el menú', async () => {
    ClientPortalLinksAPI.create.mockResolvedValue({
      data: { link: { url: 'u' } },
    });
    const wrapper = await mountButton(null);
    await wrapper.find('button').trigger('click');
    await wrapper.find('[data-test="portal-create"]').trigger('click');
    await flushPromises();
    expect(ClientPortalLinksAPI.create).toHaveBeenCalledWith({ contact_id: 7 });
  });
});
