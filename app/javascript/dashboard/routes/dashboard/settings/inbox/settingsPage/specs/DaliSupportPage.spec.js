import { mount } from '@vue/test-utils';
import DaliSupportAPI from 'dashboard/api/daliSupport';
import { useAlert } from 'dashboard/composables';
import DaliSupportPage from '../DaliSupportPage.vue';

vi.mock('dashboard/api/daliSupport', () => ({
  default: { show: vi.fn(), update: vi.fn(), unlink: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const LINK = {
  id: 3,
  user: 'Ana',
  email: 'ana@example.com',
  channel: 'WhatsApp',
  who: '····1234',
  last_used_at: 1766500000,
};
const OFF = {
  available: true,
  active: false,
  blocker: null,
  chat_enabled: true,
  agent_name: 'Dali Soporte',
  channel: 'WhatsApp',
  linked: 1,
  links: [LINK],
  questions_today: 4,
};
const byTest = name => `[data-test="dali-support-${name}"]`;
const flush = () =>
  new Promise(resolve => {
    setTimeout(resolve);
  });
const open = settings =>
  mount(DaliSupportPage, {
    propsData: { inbox: { id: 9 }, initial: { ...OFF, ...settings } },
    mocks: {
      $t: (key, vars) =>
        vars ? `${key}:${Object.values(vars).join('|')}` : key,
    },
    stubs: {
      SettingsSection: { template: '<div><slot /></div>' },
      'woot-button': {
        props: ['isDisabled'],
        template:
          '<button :disabled="isDisabled" @click="$emit(\'click\')"><slot /></button>',
      },
    },
  });

describe('DaliSupportPage', () => {
  beforeEach(() => vi.clearAllMocks());

  it('se activa y se desactiva', async () => {
    DaliSupportAPI.update.mockResolvedValue({ data: { ...OFF, active: true } });
    const wrapper = open();
    await wrapper.find(byTest('toggle')).trigger('click');
    await flush();
    expect(DaliSupportAPI.update).toHaveBeenCalledWith(9, true);
    expect(wrapper.find(byTest('status')).text()).toContain('.ON');
    expect(wrapper.emitted('change')[0][0].active).toBe(true);

    await wrapper.find(byTest('toggle')).trigger('click');
    expect(DaliSupportAPI.update).toHaveBeenLastCalledWith(9, false);
  });

  it('con otro agente no deja activar y dice cuál; activa sí deja apagar', () => {
    const blocker = { kind: 'agent', name: 'Vendedor' };
    const wrapper = open({ blocker });
    expect(wrapper.find(byTest('toggle')).attributes('disabled')).toBeDefined();
    expect(wrapper.find(byTest('problem')).text()).toContain(
      'BLOCKED.AGENT:Vendedor'
    );
    expect(
      open({ blocker, active: true })
        .find(byTest('toggle'))
        .attributes('disabled')
    ).toBeUndefined();
  });

  it('si le pusieron otro agente mientras tanto, lo dice', async () => {
    DaliSupportAPI.update.mockRejectedValue({
      response: {
        data: { settings: { ...OFF, blocker: { kind: 'bot', name: 'X' } } },
      },
    });
    const wrapper = open();
    await wrapper.find(byTest('toggle')).trigger('click');
    await flush();
    expect(useAlert).toHaveBeenCalledWith(
      expect.stringContaining('BLOCKED.BOT')
    );
  });

  it('sin vinculados explica para qué sirve y lleva por el código', () => {
    const wrapper = open({ links: [], link_url: 'https://x/hc/ayuda' });
    expect(wrapper.text()).toContain('LINKS.WHY:Dali Soporte');
    expect(wrapper.find(byTest('link-url')).attributes('href')).toBe(
      'https://x/hc/ayuda'
    );
    expect(open().find(byTest('link-url')).exists()).toBe(false);
  });

  it('pregunta antes de desvincular a alguien', async () => {
    DaliSupportAPI.unlink.mockResolvedValue({
      data: { ...OFF, linked: 0, links: [] },
    });
    const wrapper = open();
    await wrapper.find(byTest('unlink')).trigger('click');
    expect(DaliSupportAPI.unlink).not.toHaveBeenCalled();
    await wrapper.find(byTest('unlink-yes')).trigger('click');
    await flush();
    expect(DaliSupportAPI.unlink).toHaveBeenCalledWith(9, 3);
    expect(wrapper.find(byTest('link')).exists()).toBe(false);
  });
});
