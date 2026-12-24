import { shallowMount } from '@vue/test-utils';
import CaseNotesAPI from 'dashboard/api/caseNotes';
import CaseInvestigateButton from '../CaseInvestigateButton.vue';

vi.mock('dashboard/api/caseNotes', () => ({
  default: { getInvestigation: vi.fn(), startInvestigation: vi.fn() },
}));

const flush = () => vi.advanceTimersByTimeAsync(0);

const reply = (status, extra = {}) => ({
  data: { available: true, investigation: status && { status, ...extra } },
});

describe('CaseInvestigateButton', () => {
  let emit;

  const mountIt = () =>
    shallowMount(CaseInvestigateButton, {
      propsData: { ticketId: 7 },
      mocks: { $t: key => key, $emitter: { emit } },
      stubs: { 'woot-button': true },
      directives: { tooltip: () => {} },
    });

  beforeEach(() => {
    vi.useFakeTimers();
    vi.clearAllMocks();
    emit = vi.fn();
  });
  afterEach(() => vi.useRealTimers());

  it('si el caso no dice de qué empresa es, no se ofrece', async () => {
    CaseNotesAPI.getInvestigation.mockResolvedValue({
      data: { available: false, investigation: null },
    });
    const wrapper = mountIt();
    await flush();
    expect(wrapper.find('[data-test=case-investigate]').exists()).toBe(false);
  });

  it('espera a que termine, recarga las notas y avisa', async () => {
    CaseNotesAPI.getInvestigation.mockResolvedValueOnce(reply(null));
    const wrapper = mountIt();
    await flush();
    expect(wrapper.vm.investigable).toBe(true);

    CaseNotesAPI.startInvestigation.mockResolvedValue(reply('running'));
    CaseNotesAPI.getInvestigation
      .mockRejectedValueOnce(new Error('red'))
      .mockResolvedValueOnce(reply('finished'));
    await wrapper.vm.investigate();
    expect(wrapper.vm.investigating).toBe(true);
    await vi.advanceTimersByTimeAsync(5000);
    expect(wrapper.vm.investigating).toBe(true);
    await vi.advanceTimersByTimeAsync(5000);
    expect(wrapper.vm.investigating).toBe(false);
    expect(wrapper.emitted().done).toHaveLength(1);
    expect(emit).toHaveBeenCalledWith('newToastMessage', {
      message: 'CASE_TICKETS.INVESTIGATION.DONE',
    });
  });

  it('una que ya había terminado no avisa al abrir el caso', async () => {
    CaseNotesAPI.getInvestigation.mockResolvedValue(reply('finished'));
    mountIt();
    await flush();
    expect(emit).not.toHaveBeenCalled();
  });

  it('dice por qué no se pudo', async () => {
    CaseNotesAPI.getInvestigation.mockResolvedValue(reply(null));
    const wrapper = mountIt();
    await flush();
    CaseNotesAPI.startInvestigation.mockRejectedValue({
      response: { data: { error: 'tope' } },
    });
    await wrapper.vm.investigate();
    expect(wrapper.vm.investigating).toBe(false);
    expect(emit).toHaveBeenCalledWith('newToastMessage', { message: 'tope' });
  });
});
