import { mount } from '@vue/test-utils';
import PortalChatChannels from '../components/PortalChatChannels.vue';
import CommunityAPI from '../api/community';

vi.mock('../api/community', () => ({
  default: {
    chatChannels: vi.fn(),
    channelCode: vi.fn(),
    unlinkChannel: vi.fn(),
  },
}));

const LINK = { id: 3, channel: 'WhatsApp', who: '····1234' };
const byTest = name => `[data-test="portal-chat-channels${name}"]`;
const settle = async () => {
  await Promise.resolve();
  await Promise.resolve();
  await Promise.resolve();
};
let wrapper;

const open = async data => {
  CommunityAPI.chatChannels.mockResolvedValue({ data });
  wrapper = mount(PortalChatChannels, {
    propsData: { portalSlug: 'p', t: key => key, agentName: 'Dali' },
  });
  await settle();
  const toggle = wrapper.find(byTest('-toggle'));
  if (toggle.exists()) await toggle.trigger('click');
};

beforeEach(() => vi.useFakeTimers());
afterEach(() => {
  wrapper.destroy();
  vi.useRealTimers();
});

describe('PortalChatChannels', () => {
  it('no sale si el servidor no lo ofrece y no hay ninguno', async () => {
    await open({ enabled: false, links: [] });
    expect(wrapper.find(byTest('')).exists()).toBe(false);
  });

  it('apagado, deja quitar los que ya había pero no saca códigos', async () => {
    await open({ enabled: false, links: [LINK] });
    expect(wrapper.find(byTest('-link')).text()).toContain('WhatsApp ····1234');
    expect(wrapper.find(byTest('-get')).exists()).toBe(false);
  });

  it('muestra el código y lo quita cuando el canal ya se vinculó', async () => {
    CommunityAPI.channelCode.mockResolvedValue({
      data: { code: 'DALI ABCD-2345', minutes: 10 },
    });
    await open({ enabled: true, links: [] });
    await wrapper.find(byTest('-get')).trigger('click');
    await settle();
    expect(wrapper.find(byTest('-code')).text()).toBe('DALI ABCD-2345');

    CommunityAPI.chatChannels.mockResolvedValue({
      data: { enabled: true, links: [LINK] },
    });
    vi.advanceTimersByTime(5000);
    await settle();
    await settle();
    expect(wrapper.find(byTest('-code')).exists()).toBe(false);
    expect(wrapper.findAll(byTest('-link')).length).toBe(1);
  });

  it('dice a dónde mandar el código, con liga si el canal la tiene', async () => {
    CommunityAPI.channelCode.mockResolvedValue({
      data: {
        code: 'DALI ABCD-2345',
        minutes: 10,
        targets: [
          { channel: 'Telegram', name: '@bot', url: 'https://t.me/bot' },
          { channel: 'Messenger', name: 'Soporte', url: null },
        ],
      },
    });
    await open({ enabled: true, links: [] });
    await wrapper.find(byTest('-get')).trigger('click');
    await settle();
    const targets = wrapper.findAll(byTest('-target'));
    expect(targets.at(0).find('a').attributes('href')).toBe('https://t.me/bot');
    expect(targets.at(1).text()).toContain('Soporte');
    expect(targets.at(1).find('a').exists()).toBe(false);
  });

  it('pregunta antes de desvincular', async () => {
    CommunityAPI.unlinkChannel.mockResolvedValue({});
    await open({ enabled: true, links: [LINK] });
    await wrapper.find(byTest('-unlink')).trigger('click');
    expect(CommunityAPI.unlinkChannel).not.toHaveBeenCalled();
    await wrapper.find(byTest('-unlink-yes')).trigger('click');
    await settle();
    expect(CommunityAPI.unlinkChannel).toHaveBeenCalledWith('p', 3);
    expect(wrapper.find(byTest('-link')).exists()).toBe(false);
  });
});
