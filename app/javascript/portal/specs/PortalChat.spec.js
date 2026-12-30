import { mount } from '@vue/test-utils';
import PortalChat from '../components/PortalChat.vue';
import CommunityAPI from '../api/community';

vi.mock('../api/community', () => ({
  default: {
    chat: vi.fn(),
    ask: vi.fn(),
    connectionLost: vi.fn(),
    changeCompany: vi.fn(),
    chatHistory: vi.fn(),
    hideChat: vi.fn(),
    renameChat: vi.fn(),
  },
}));

const ACME = { id: 1, name: 'Acme', role: 'Administrador' };
const BETA = { id: 2, name: 'Beta', role: 'Vendedor' };
const flush = () =>
  new Promise(resolve => {
    setTimeout(resolve);
  });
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

const HISTORY = [
  { id: 7, title: 'La de hoy', last_message_at: Date.now() / 1000 },
  {
    id: 5,
    title: 'La vieja',
    last_message_at: 1600000000,
    company_name: 'Acme',
    has_case: true,
  },
];

let mounted = null;
afterEach(() => mounted && mounted.destroy());

const open = async ({ company, messages = [] }) => {
  CommunityAPI.chat.mockResolvedValue({
    data: { chat_id: 7, viewer: { identified: true }, messages, company },
  });
  CommunityAPI.chatHistory.mockResolvedValue({
    data: { chats: HISTORY.map(chat => ({ ...chat })), more: false },
  });
  const wrapper = mount(PortalChat, {
    propsData: {
      portalSlug: 'p',
      active: true,
      translations: { chat_company_now: 'Ahora hablamos de %{company}' },
    },
  });
  mounted = wrapper;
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
    expect(CommunityAPI.changeCompany).toHaveBeenCalledWith('p', 2, 7);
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
    expect(CommunityAPI.ask).toHaveBeenCalledWith('p', 'Beta', '', 7);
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

describe('PortalChat · historial', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    window.location.hash = '';
  });

  it('agrupa por fecha, abre una vieja y la deja en la dirección', async () => {
    const wrapper = await open({ company: null });
    expect(window.location.hash).toBe('#preguntale-7');
    const items = wrapper.findAll(byTest('portal-chat-history-open'));
    expect(items.length).toBe(2);
    expect(items.at(1).text()).toContain('Acme · chat_history_case');

    CommunityAPI.chat.mockResolvedValue({
      data: { chat_id: 5, viewer: { identified: true }, messages: [reply(1)] },
    });
    await items.at(1).trigger('click');
    await flush();
    expect(CommunityAPI.chat).toHaveBeenLastCalledWith('p', 5);
    expect(window.location.hash).toBe('#preguntale-5');
    expect(wrapper.findAll(byTest('portal-chat-assistant')).length).toBe(1);
  });

  it('«Preguntar a Dali» del Probador deja la pregunta escrita, sin enviarla', async () => {
    const question = '¿Por qué? http://x/conversations/4?messageId=9';
    window.location.hash = `#preguntale?texto=${encodeURIComponent(question)}`;
    const wrapper = await open({ company: null });
    expect(wrapper.vm.question).toBe(question);
    expect(CommunityAPI.ask).not.toHaveBeenCalled();
    expect(window.location.hash).toBe('#preguntale-7');
  });

  it('la liga a una plática que no es suya abre la de siempre', async () => {
    window.location.hash = '#preguntale-99';
    CommunityAPI.chat.mockRejectedValueOnce({ response: { status: 404 } });
    const wrapper = await open({ company: null });
    expect(CommunityAPI.chat.mock.calls).toEqual([
      ['p', 99],
      ['p', undefined],
    ]);
    expect(window.location.hash).toBe('#preguntale-7');
    expect(wrapper.find(byTest('portal-chat-error')).exists()).toBe(false);
  });

  it('quitarla pide confirmar y, si era la abierta, cambia de plática', async () => {
    const wrapper = await open({ company: null });
    await wrapper.find(byTest('portal-chat-history-remove')).trigger('click');
    expect(CommunityAPI.hideChat).not.toHaveBeenCalled();
    CommunityAPI.hideChat.mockResolvedValue({});
    CommunityAPI.chat.mockResolvedValue({
      data: { chat_id: null, viewer: { identified: true }, messages: [] },
    });
    await wrapper
      .find(byTest('portal-chat-history-remove-yes'))
      .trigger('click');
    await flush();
    expect(CommunityAPI.hideChat).toHaveBeenCalledWith('p', 7);
    expect(wrapper.findAll(byTest('portal-chat-history-item')).length).toBe(1);
    expect(window.location.hash).toBe('#preguntale');
  });
});

describe('PortalChat · se corta la conexión', () => {
  const settle = async () => {
    for (let i = 0; i < 12; i += 1) await Promise.resolve(); // eslint-disable-line no-await-in-loop
  };
  const next = async () => {
    vi.advanceTimersByTime(3000);
    await settle();
  };
  const mine = { id: 21, role: 'user', content: '¿qué hago en Meta?' };
  const serve = messages =>
    CommunityAPI.chat.mockResolvedValue({ data: { chat_id: 7, messages } });
  const errorShown = wrapper => wrapper.find(byTest('portal-chat-error'));

  beforeEach(() => {
    vi.clearAllMocks();
    window.sessionStorage.clear();
    CommunityAPI.connectionLost.mockResolvedValue({});
  });
  afterEach(() => vi.useRealTimers());
  const reported = () =>
    CommunityAPI.connectionLost.mock.calls.map(([, data]) => data);

  const askAndLose = async (failure, saved) => {
    const wrapper = await open({ messages: [reply(20)] });
    vi.useFakeTimers();
    CommunityAPI.chat.mockClear();
    CommunityAPI.ask.mockRejectedValue(failure);
    if (saved) serve([reply(20), ...saved]);
    wrapper.setData({ question: mine.content });
    wrapper.vm.ask();
    await settle();
    return wrapper;
  };

  it('si la pregunta llegó, espera y enseña la respuesta sin repetir la pregunta ni marcar error', async () => {
    const wrapper = await askAndLose(new Error('Network Error'), [mine]);
    expect(wrapper.vm.sending).toBe(true);
    serve([reply(20), mine, reply(22)]);
    await next();
    expect(wrapper.vm.sending).toBe(false);
    expect(errorShown(wrapper).exists()).toBe(false);
    expect(wrapper.findAll(byTest('portal-chat-user'))).toHaveLength(1);
    expect(wrapper.vm.messages.map(m => m.id)).toEqual([
      20,
      expect.stringMatching(/^tmp-/),
      22,
    ]);
    expect(CommunityAPI.ask).toHaveBeenCalledTimes(1);
    // L1: avisa que se cortó, sin lo que se escribió.
    expect(reported()).toEqual([
      { chatId: 7, secondsAgo: 3, outcome: 'answered' },
    ]);
  });

  it('sigue buscando aunque la red tarde en volver', async () => {
    const wrapper = await askAndLose({ response: { status: 524 } }, [mine]);
    CommunityAPI.chat.mockRejectedValue(new Error('sin red'));
    for (let i = 0; i < 4; i += 1) await next(); // eslint-disable-line no-await-in-loop
    expect(errorShown(wrapper).exists()).toBe(false);
    serve([reply(20), mine, reply(22)]);
    await next();
    expect(wrapper.vm.messages.map(m => m.id)).toContain(22);
  });

  it('si no llegó, dice que no se pudo enviar', async () => {
    const wrapper = await askAndLose(new Error('Network Error'), []);
    expect(errorShown(wrapper).exists()).toBe(false);
    await next();
    expect(errorShown(wrapper).text()).toBe('errors.generic');
    expect(reported()[0].outcome).toBe('not_sent');
    expect(wrapper.vm.sending).toBe(false);
  });

  it('si llegó y no hay respuesta, pide recargar en vez de volver a preguntar', async () => {
    const wrapper = await askAndLose(new Error('Network Error'), [mine]);
    for (let i = 0; i < 25; i += 1) await next(); // eslint-disable-line no-await-in-loop
    expect(errorShown(wrapper).text()).toBe('errors.connection');
    expect(reported()[0].outcome).toBe('unanswered');
  });

  it('si sigue sin red, el aviso del corte sale al volver a abrir el chat, una sola vez', async () => {
    CommunityAPI.connectionLost.mockRejectedValueOnce(new Error('sin red'));
    const wrapper = await askAndLose(new Error('Network Error'), [mine]);
    serve([reply(20), mine, reply(22)]);
    await next();
    vi.useRealTimers();
    wrapper.destroy();
    await open({ messages: [] });
    await open({ messages: [] });
    expect(reported().map(data => data.outcome)).toEqual([
      'answered',
      'answered',
    ]);
  });

  it('un error del servidor o el tope del día no se buscan', async () => {
    const wrapper = await askAndLose({ response: { status: 429 } });
    expect(errorShown(wrapper).text()).toBe('chat_limit');
    expect(CommunityAPI.chat).not.toHaveBeenCalled();
    expect(reported()).toEqual([]);
  });
});

describe('PortalChat · investigar a fondo', () => {
  const POLL = 5000;
  const waiting = reply(10, null, { investigating: true });
  const answer = reply(12, null, { choices: ['Ya quedó', 'Sigue igual'] });
  const settle = async () => {
    for (let i = 0; i < 5; i += 1) await Promise.resolve(); // eslint-disable-line no-await-in-loop
  };
  const next = async () => {
    vi.advanceTimersByTime(POLL);
    await settle();
  };
  const serve = messages =>
    CommunityAPI.chat.mockResolvedValue({ data: { chat_id: 7, messages } });

  beforeEach(() => vi.clearAllMocks());
  afterEach(() => vi.useRealTimers());

  const openWaiting = async () => {
    const wrapper = await open({ messages: [{ ...waiting }] });
    vi.useFakeTimers();
    wrapper.vm.schedulePoll();
    CommunityAPI.chat.mockClear();
    return wrapper;
  };

  it('avisa, no pide calificar todavía y la respuesta llega sola con sus botones', async () => {
    const wrapper = await openWaiting();
    expect(wrapper.find(byTest('portal-chat-investigating')).exists()).toBe(
      true
    );
    expect(wrapper.find(byTest('portal-chat-up')).exists()).toBe(false);

    serve([{ ...waiting }]);
    await next();
    expect(wrapper.findAll(byTest('portal-chat-assistant'))).toHaveLength(1);

    serve([{ ...waiting, investigating: false }, { ...answer }]);
    await next();
    expect(wrapper.find(byTest('portal-chat-investigating')).exists()).toBe(
      false
    );
    expect(wrapper.find(byTest('portal-chat-choices')).text()).toContain(
      'Ya quedó'
    );
    await next();
    await next();
    expect(CommunityAPI.chat).toHaveBeenCalledTimes(2);
  });

  it('lo que escribió mientras no se repite, y un error de red no la detiene', async () => {
    const wrapper = await openWaiting();
    const mine = { id: 'tmp-1', role: 'user', content: 'otra duda' };
    wrapper.vm.messages.push(mine);
    CommunityAPI.chat.mockRejectedValueOnce(new Error('sin red'));
    await next();
    serve([
      { ...waiting, investigating: false },
      { ...mine, id: 11 },
      { ...answer },
    ]);
    await next();
    expect(wrapper.findAll(byTest('portal-chat-user'))).toHaveLength(1);
    expect(wrapper.vm.messages.map(m => m.id)).toEqual([10, 'tmp-1', 12]);
  });

  it('mientras pregunta otra cosa espera, y al cerrar deja de consultar', async () => {
    const wrapper = await openWaiting();
    wrapper.setData({ sending: true });
    await next();
    expect(CommunityAPI.chat).not.toHaveBeenCalled();
    wrapper.setData({ sending: false });
    wrapper.destroy();
    mounted = null;
    await next();
    expect(CommunityAPI.chat).not.toHaveBeenCalled();
  });
});
