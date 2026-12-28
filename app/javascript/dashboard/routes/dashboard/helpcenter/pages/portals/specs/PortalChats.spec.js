import { mount } from '@vue/test-utils';
import { reactive } from 'vue';
import PortalCommentsAPI from 'dashboard/api/helpCenter/portalComments';
import PortalChats from '../PortalChats.vue';

const state = vi.hoisted(() => ({ route: null, push: null, alert: null }));

vi.mock('dashboard/api/helpCenter/portalComments', () => ({
  default: { chats: vi.fn(), chat: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: m => state.alert(m) }));
vi.mock('dashboard/composables/useI18n', () => ({
  useI18n: () => ({ t: key => key }),
}));
vi.mock('dashboard/composables/store', () => ({
  useStoreGetters: () => ({ getCurrentAccountId: { value: 2 } }),
}));
vi.mock('dashboard/composables/route', () => ({
  useRoute: () => state.route,
  useRouter: () => ({ push: state.push }),
}));

const CHAT = {
  id: 7,
  title: 'Mi canal falla',
  author_name: 'Pedro',
  author_email: 'p@example.com',
  companies: ['Acme'],
  results: ['down'],
  last_message_at: 1766500000,
};
const byTest = name => `[data-test="${name}"]`;
const flush = () =>
  new Promise(resolve => {
    setTimeout(resolve);
  });

const open = async query => {
  state.route = reactive({ params: { portalSlug: 'p' }, query });
  state.push = vi.fn(to => {
    state.route.query = to.query;
    return Promise.resolve();
  });
  state.alert = vi.fn();
  PortalCommentsAPI.chats.mockResolvedValue({
    data: { payload: [CHAT], meta: { total: 1, per_page: 25 } },
  });
  const wrapper = mount(PortalChats, {
    mocks: { $t: key => key },
    stubs: {
      Spinner: true,
      EmptyState: true,
      TableFooter: true,
      'woot-button': true,
      'router-link': true,
    },
    directives: { dompurifyHtml: () => {} },
  });
  await flush();
  return wrapper;
};

describe('PortalChats', () => {
  beforeEach(() => vi.clearAllMocks());

  it('dice por qué canal llegó y lleva a su conversación', async () => {
    PortalCommentsAPI.chat.mockResolvedValue({
      data: {
        chat: { ...CHAT, channel: 'WhatsApp', conversation_id: 41 },
        messages: [],
      },
    });
    const wrapper = await open({ tab: 'chats', chat: '7' });
    expect(
      wrapper.find(byTest('community-chat-conversation')).attributes('to')
    ).toContain('/accounts/2/conversations/41');
  });

  it('filtra por resultado y, al elegir una, la abre completa', async () => {
    const wrapper = await open({ tab: 'chats' });
    await wrapper.find(byTest('community-chats-result')).setValue('down');
    await flush();
    expect(PortalCommentsAPI.chats).toHaveBeenLastCalledWith(
      expect.objectContaining({ portalSlug: 'p', result: 'down', page: 1 })
    );

    PortalCommentsAPI.chat.mockResolvedValue({
      data: {
        chat: CHAT,
        messages: [
          { id: 1, role: 'user', content: '<b>hola</b>', created_at: 1 },
        ],
      },
    });
    await wrapper.find(byTest('community-chats-row')).trigger('click');
    await flush();
    expect(state.push).toHaveBeenCalledWith({
      query: { tab: 'chats', chat: 7 },
    });
    const message = wrapper.find(byTest('community-chat-message-user'));
    expect(message.text()).toContain('<b>hola</b>');
  });

  it('una liga a una plática que ya no existe avisa y vuelve a la lista', async () => {
    PortalCommentsAPI.chat.mockRejectedValue(new Error('404'));
    const wrapper = await open({ tab: 'chats', chat: '99' });
    expect(state.alert).toHaveBeenCalledWith(
      'HELP_CENTER.COMMUNITY_MODERATION.CHATS.NOT_FOUND'
    );
    expect(wrapper.find(byTest('community-chats-row')).exists()).toBe(true);
  });
});
