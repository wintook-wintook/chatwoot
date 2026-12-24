import { mount } from '@vue/test-utils';
import PortalChannelTest from '../components/PortalChannelTest.vue';
import CommunityAPI from '../api/community';

vi.mock('../api/community', () => ({ default: { channelTest: vi.fn() } }));

const TEST = {
  id: 1,
  status: 'ready',
  mode: 'receive_first',
  code: 'DALI-1234',
  inbox_name: 'Telegram',
  address: '@acme',
  link: 'https://t.me/acme',
  send_status: 'pending',
  receive_status: 'pending',
};
const open = test =>
  mount(PortalChannelTest, {
    propsData: { portalSlug: 'p', messageId: 9, test, t: key => key },
  });
const answer = (test, message = null) =>
  CommunityAPI.channelTest.mockResolvedValueOnce({
    data: { test: { ...TEST, ...test }, message },
  });

describe('PortalChannelTest', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    vi.useFakeTimers();
  });
  afterEach(() => vi.useRealTimers());

  it('empieza con el botón, pregunta sola y al terminar avisa y deja de preguntar', async () => {
    const wrapper = open(TEST);
    await vi.advanceTimersByTimeAsync(9000);
    expect(CommunityAPI.channelTest).not.toHaveBeenCalled();

    answer({ status: 'running' });
    await wrapper
      .find('[data-test="portal-channel-test-start"]')
      .trigger('click');
    await vi.advanceTimersByTimeAsync(0);
    expect(CommunityAPI.channelTest).toHaveBeenCalledWith('p', 9, 'start');
    await wrapper.setProps({ test: wrapper.emitted().update[0][0] });
    expect(wrapper.text()).toContain('DALI-1234');

    answer({ status: 'done', receive_status: 'received' }, { id: 10 });
    await vi.advanceTimersByTimeAsync(4000);
    expect(wrapper.emitted().done).toEqual([[{ id: 10 }]]);
    await vi.advanceTimersByTimeAsync(20000);
    expect(CommunityAPI.channelTest).toHaveBeenCalledTimes(2);
    wrapper.destroy();
  });

  it('al recargar sigue esperando; sin red insiste y sin permiso se detiene', async () => {
    const wrapper = open({ ...TEST, status: 'running' });
    CommunityAPI.channelTest.mockRejectedValueOnce(new Error('red'));
    await vi.advanceTimersByTimeAsync(4000);
    CommunityAPI.channelTest.mockRejectedValueOnce({
      response: { status: 403, data: '' },
    });
    await vi.advanceTimersByTimeAsync(4000);
    expect(wrapper.text()).toContain('errors.generic');
    await vi.advanceTimersByTimeAsync(20000);
    expect(CommunityAPI.channelTest).toHaveBeenCalledTimes(2);
    wrapper.destroy();
  });
});
