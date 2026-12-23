import { mount } from '@vue/test-utils';
import PortalChat from '../components/PortalChat.vue';
import CommunityAPI from '../api/community';

vi.mock('../api/community', () => ({
  default: { chat: vi.fn(), ask: vi.fn(), changeCompany: vi.fn() },
}));

const ACME = { id: 1, name: 'Acme', role: 'Administrador' };
const BETA = { id: 2, name: 'Beta', role: 'Vendedor' };
const flush = () => new Promise(resolve => setTimeout(resolve));
const byTest = name => `[data-test="${name}"]`;
const reply = (id, company, extra = {}) => ({
  id,
  role: 'assistant',
  content: `r${id}`,
  answered: true,
  choices: [],
  fixes: [],
  company_id: company && company.id,
  company_name: company && company.name,
  ...extra,
});

const open = async ({ company, messages = [] }) => {
  CommunityAPI.chat.mockResolvedValue({
    data: { viewer: { identified: true }, messages, company },
  });
  const wrapper = mount(PortalChat, {
    propsData: {
      portalSlug: 'p',
      active: true,
      translations: { chat_company_now: 'Ahora hablamos de %{company}' },
    },
  });
  await flush();
  return wrapper;
};

describe('PortalChat · empresa', () => {
  beforeEach(() => vi.clearAllMocks());

  it('con una sola empresa muestra su nombre y rol, sin menú', async () => {
    const wrapper = await open({ company: { current: 1, options: [ACME] } });
    expect(wrapper.find(byTest('portal-chat-company-name')).text()).toBe(
      'Acme · Administrador'
    );
    expect(wrapper.find(byTest('portal-chat-company-select')).exists()).toBe(
      false
    );
  });

  it('en portales de clientes no aparece', async () => {
    const wrapper = await open({ company: null });
    expect(wrapper.find(byTest('portal-chat-company')).exists()).toBe(false);
  });

  it('al cambiar pone la línea y esconde los botones de la otra empresa', async () => {
    const wrapper = await open({
      company: { current: 1, options: [ACME, BETA] },
      messages: [reply(9, ACME, { choices: ['Revisa a fondo «Ventas»'] })],
    });
    expect(wrapper.find(byTest('portal-chat-choices')).exists()).toBe(true);
    CommunityAPI.changeCompany.mockResolvedValue({
      data: { company: { current: 2, options: [ACME, BETA] } },
    });
    await wrapper.find(byTest('portal-chat-company-select')).setValue('2');
    await flush();
    expect(CommunityAPI.changeCompany).toHaveBeenCalledWith('p', 2);
    expect(wrapper.find(byTest('portal-chat-company-line')).text()).toBe(
      'Ahora hablamos de Beta'
    );
    expect(wrapper.find(byTest('portal-chat-choices')).exists()).toBe(false);
  });

  it('si falla, el menú regresa a la empresa de antes', async () => {
    const wrapper = await open({
      company: { current: 1, options: [ACME, BETA] },
    });
    CommunityAPI.changeCompany.mockRejectedValue(new Error('403'));
    const select = wrapper.find(byTest('portal-chat-company-select'));
    await select.setValue('2');
    await flush();
    expect(select.element.value).toBe('1');
    expect(wrapper.find(byTest('portal-chat-error')).exists()).toBe(true);
  });

  it('si Dali pregunta la empresa, elegir en el menú contesta esa pregunta', async () => {
    const wrapper = await open({
      company: { current: null, options: [ACME, BETA] },
      messages: [reply(9, null, { choices: ['Acme', 'Beta'] })],
    });
    CommunityAPI.ask.mockResolvedValue({
      data: {
        message: reply(11, BETA),
        company: { current: 2, options: [ACME, BETA] },
      },
    });
    await wrapper.find(byTest('portal-chat-company-select')).setValue('2');
    await flush();
    expect(CommunityAPI.changeCompany).not.toHaveBeenCalled();
    expect(CommunityAPI.ask).toHaveBeenCalledWith('p', 'Beta', '');
    expect(wrapper.find(byTest('portal-chat-company-line')).exists()).toBe(
      false
    );
  });

  it('cada globo dice quién habla y un nombre con HTML sale como texto', async () => {
    const wrapper = await open({
      company: { current: 1, options: [ACME, BETA] },
      messages: [
        { ...reply(8, ACME), role: 'user', author_name: 'Ana' },
        reply(9, ACME, { author_name: '<b>Dali</b>' }),
      ],
    });
    const names = wrapper.findAll(byTest('portal-chat-author'));
    expect(names.at(0).text()).toBe('Ana');
    expect(names.at(1).text()).toContain('<b>Dali</b>');
    expect(names.at(1).text()).toContain('· Acme');
    expect(names.at(1).find('b').exists()).toBe(false);
  });
});
