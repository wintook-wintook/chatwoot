import { createLocalVue, shallowMount } from '@vue/test-utils';
import VueI18n from 'vue-i18n';
import i18n from 'dashboard/i18n';
import ShareDemoModal from '../ShareDemoModal.vue';
import AgentDemoLinksAPI from 'dashboard/api/agentDemoLinks';

vi.mock('dashboard/api/agentDemoLinks', () => ({
  default: { list: vi.fn(), create: vi.fn(), update: vi.fn() },
}));
vi.mock('shared/helpers/clipboard', () => ({ copyTextToClipboard: vi.fn() }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const localVue = createLocalVue();
localVue.use(VueI18n);
const i18nConfig = new VueI18n({ locale: 'es', messages: i18n });
const flush = () =>
  new Promise(resolve => {
    setTimeout(resolve);
  });

const link = {
  id: 3,
  name: 'Demo Pérez',
  url: 'https://x/prueba/abc',
  expires_at: '2026-12-25T23:59:59Z',
  active: true,
  usable: true,
  expired: false,
  opens: 2,
  chats: 1,
};

describe('Compartir prueba', () => {
  it('crea la liga con los días que se escriben', async () => {
    AgentDemoLinksAPI.list.mockResolvedValue({
      data: { links: [], default_days: 7, inbox_id: 9 },
    });
    AgentDemoLinksAPI.create.mockResolvedValue({ data: { link } });
    const wrapper = shallowMount(ShareDemoModal, {
      localVue,
      i18n: i18nConfig,
      propsData: { show: true, agentId: 5, agentName: 'Sofi' },
      mocks: { $route: { params: { accountId: 1 } } },
      stubs: { 'woot-modal': { template: '<div><slot /></div>' } },
    });
    await flush();
    expect(wrapper.vm.days).toBe(7);
    wrapper.vm.days = 15;
    wrapper.vm.name = 'Demo Pérez';
    await wrapper.vm.create();
    expect(AgentDemoLinksAPI.create).toHaveBeenCalledWith({
      agent_id: 5,
      days: 15,
      name: 'Demo Pérez',
      max_messages: 40,
    });
    expect(wrapper.vm.whatsappUrl(link)).toContain(
      encodeURIComponent('https://x/prueba/abc')
    );
  });

  it('alarga o apaga una liga', async () => {
    AgentDemoLinksAPI.list.mockResolvedValue({ data: { links: [link] } });
    AgentDemoLinksAPI.update.mockResolvedValue({
      data: { link: { ...link, active: false, usable: false } },
    });
    const wrapper = shallowMount(ShareDemoModal, {
      localVue,
      i18n: i18nConfig,
      propsData: { show: true, agentId: 5 },
      mocks: { $route: { params: { accountId: 1 } } },
      stubs: { 'woot-modal': { template: '<div><slot /></div>' } },
    });
    await flush();
    await wrapper.vm.update(link, { active: false });
    expect(AgentDemoLinksAPI.update).toHaveBeenCalledWith(3, { active: false });
    expect(wrapper.vm.status(wrapper.vm.links[0])).toBe('Apagada');
  });
});
