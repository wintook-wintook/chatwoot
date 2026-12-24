import { mount } from '@vue/test-utils';
import PortalCommentsAPI from 'dashboard/api/helpCenter/portalComments';
import PortalSupportReport from '../PortalSupportReport.vue';

const state = vi.hoisted(() => ({ push: null, alert: null }));

vi.mock('dashboard/api/helpCenter/portalComments', () => ({
  default: { supportReport: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: m => state.alert(m) }));
vi.mock('dashboard/composables/useI18n', () => ({
  useI18n: () => ({ t: key => key }),
}));
vi.mock('dashboard/composables/route', () => ({
  useRoute: () => ({ params: { portalSlug: 'p' }, query: {} }),
  useRouter: () => ({ push: state.push }),
}));

const ROW = {
  total: 4,
  resolved: 1,
  escalated: 1,
  unconfirmed: 1,
  no_cause: 2,
};
const REPORT = {
  days: 30,
  totals: { ...ROW, open: 1, unresolved: 0 },
  topics: [{ topic: 'channel', ...ROW }],
  causes: [{ code: 'c', title: 'Se desconectó', count: 2 }],
  pending: [
    {
      id: 1,
      problem: 'no llegan',
      topic: null,
      status: 'open',
      chat_id: 9,
      created_at: 1766500000,
    },
    {
      id: 2,
      problem: 'del panel',
      topic: 'channel',
      status: 'unconfirmed',
      created_at: 1766500000,
    },
  ],
};
const byTest = name => `[data-test="${name}"]`;
const flush = () =>
  new Promise(resolve => {
    setTimeout(resolve);
  });

const open = async data => {
  state.push = vi.fn(() => Promise.resolve());
  state.alert = vi.fn();
  PortalCommentsAPI.supportReport.mockReset();
  PortalCommentsAPI.supportReport.mockResolvedValue({ data });
  const wrapper = mount(PortalSupportReport, {
    mocks: { $t: key => key },
    directives: { tooltip: () => {} },
    stubs: {
      Spinner: true,
      EmptyState: true,
      'fluent-icon': true,
      'woot-button': {
        template: '<button @click="$emit(\'click\')"><slot /></button>',
      },
    },
  });
  await flush();
  return wrapper;
};

describe('PortalSupportReport', () => {
  it('cuenta cómo terminaron, por tema, y abre la plática de las pendientes', async () => {
    const wrapper = await open(REPORT);
    expect(wrapper.find(byTest('support-report-resolved')).text()).toContain(
      '1 (25%)'
    );
    expect(wrapper.find(byTest('support-report-topic')).text()).toContain(
      'TOPIC.channel'
    );
    expect(wrapper.text()).toContain('Se desconectó');
    expect(wrapper.findAll(byTest('support-report-pending'))).toHaveLength(2);
    expect(wrapper.findAll(byTest('support-report-chat'))).toHaveLength(1);
    await wrapper.find(byTest('support-report-chat')).trigger('click');
    expect(state.push).toHaveBeenCalledWith({
      query: { tab: 'chats', chat: 9 },
    });
  });

  it('cambia el periodo; sin revisiones no divide entre cero', async () => {
    const wrapper = await open({
      ...REPORT,
      totals: { total: 0 },
      topics: [],
      causes: [],
      pending: [],
    });
    expect(wrapper.find(byTest('support-report-metrics')).exists()).toBe(false);
    await wrapper.find(byTest('support-report-days-7')).trigger('click');
    expect(PortalCommentsAPI.supportReport).toHaveBeenLastCalledWith({
      portalSlug: 'p',
      days: 7,
    });
  });

  it('si no carga, avisa', async () => {
    const wrapper = await open(REPORT);
    PortalCommentsAPI.supportReport.mockRejectedValue(new Error('x'));
    await wrapper.find(byTest('support-report-days-90')).trigger('click');
    await flush();
    expect(state.alert).toHaveBeenCalled();
  });
});
