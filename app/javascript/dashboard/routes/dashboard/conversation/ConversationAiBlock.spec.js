import { shallowMount, createLocalVue } from '@vue/test-utils';
import Vuex from 'vuex';
import VueI18n from 'vue-i18n';
import i18n from 'dashboard/i18n';
import ConversationAiBlock from './ConversationAiBlock.vue';
import ReadyAgentSessionsAPI from 'dashboard/api/readyAgentSessions';

vi.mock('dashboard/api/readyAgentSessions', () => ({
  default: { take: vi.fn(() => Promise.resolve({ data: {} })) },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const localVue = createLocalVue();
localVue.use(Vuex);
localVue.use(VueI18n);
localVue.directive('tooltip', {});
const i18nConfig = new VueI18n({ locale: 'es', messages: i18n });

const mountWith = chat => {
  const actions = { setCurrentChatAssignee: vi.fn() };
  const store = new Vuex.Store({
    actions,
    getters: {
      getSelectedChat: () => chat,
      getCurrentUser: () => ({
        id: 5,
        accounts: [{ id: 1, role: 'administrator' }],
      }),
      getCurrentAccountId: () => 1,
    },
  });
  const wrapper = shallowMount(ConversationAiBlock, {
    store,
    localVue,
    i18n: i18nConfig,
    propsData: { conversationId: 9 },
    stubs: { 'woot-button': { template: '<button><slot /></button>' } },
  });
  return { wrapper, actions };
};

describe('bloque «Agente IA»', () => {
  it('dice quién la atiende y «La atiendo yo» la toma', async () => {
    const { wrapper, actions } = mountWith({
      id: 9,
      meta: { assignee: null },
      ai_agent: { function: 'campaign_seller', name: 'Clima diciembre' },
    });
    expect(wrapper.text()).toContain('Vendedor de campaña · Clima diciembre');
    await wrapper.vm.take();
    expect(ReadyAgentSessionsAPI.take).toHaveBeenCalledWith(9);
    expect(actions.setCurrentChatAssignee).toHaveBeenCalled();
    expect(wrapper.emitted('taken')).toBeTruthy();
  });

  it('sin agente no ofrece tomarla', () => {
    const { wrapper } = mountWith({ id: 9, meta: { assignee: null } });
    expect(wrapper.text()).toContain('Sin agente IA');
    expect(wrapper.vm.canTake).toBe(false);
  });
});
