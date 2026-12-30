import { shallowMount } from '@vue/test-utils';
import CaseFaultsAPI from 'dashboard/api/caseFaults';
import CaseFaultPanel from '../CaseFaultPanel.vue';

vi.mock('dashboard/api/caseFaults', () => ({
  default: { get: vi.fn(), confirm: vi.fn(), sendNotice: vi.fn() },
}));

const flush = () =>
  new Promise(resolve => {
    setTimeout(resolve);
  });

const fault = (extra = {}) => ({
  data: {
    available: true,
    writable: true,
    state: 'registered',
    confirmed: false,
    workaround: '',
    suggested_text: 'Ya corregimos la falla.',
    people: 3,
    pending: 3,
    unreachable: 0,
    told: 0,
    worked: 0,
    still: 0,
    ...extra,
  },
});

describe('CaseFaultPanel', () => {
  let emit;

  const mountIt = async reply => {
    CaseFaultsAPI.get.mockResolvedValue(reply);
    const wrapper = shallowMount(CaseFaultPanel, {
      propsData: { ticketId: 7 },
      mocks: {
        $t: key => key,
        $tc: (key, count) => `${key} ${count}`,
        $emitter: { emit },
      },
      stubs: { 'woot-button': true, 'woot-label': true },
      directives: { tooltip: () => {} },
    });
    await flush();
    return wrapper;
  };
  const has = (wrapper, name) => wrapper.find(`[data-test=${name}]`).exists();

  beforeEach(() => {
    vi.clearAllMocks();
    emit = vi.fn();
  });

  it('en un caso que no es falla nuestra no aparece', async () => {
    const wrapper = await mountIt({ data: { available: false } });
    expect(has(wrapper, 'case-fault')).toBe(false);
  });

  it('sin la casilla de publicada, o sin texto, no se puede avisar', async () => {
    const wrapper = await mountIt(fault());
    expect(wrapper.vm.text).toBe('Ya corregimos la falla.');
    await wrapper.vm.sendNotice();
    expect(CaseFaultsAPI.sendNotice).not.toHaveBeenCalled();

    await wrapper.setData({ published: true, text: '  ' });
    expect(wrapper.vm.canSend).toBe(false);
  });

  it('avisa una vez aunque se den dos clics, y recarga las notas', async () => {
    const wrapper = await mountIt(fault());
    CaseFaultsAPI.sendNotice.mockResolvedValue(
      fault({ state: 'fixed', pending: 0, told: 3, sent: 3 })
    );
    await wrapper.setData({ published: true, text: 'Listo' });
    await Promise.all([wrapper.vm.sendNotice(), wrapper.vm.sendNotice()]);

    expect(CaseFaultsAPI.sendNotice).toHaveBeenCalledTimes(1);
    expect(CaseFaultsAPI.sendNotice).toHaveBeenCalledWith(7, {
      text: 'Listo',
      published: true,
    });
    expect(emit).toHaveBeenCalledWith('newToastMessage', {
      message: 'CASE_TICKETS.FAULT.SENT 3',
    });
    expect(wrapper.emitted().changed).toHaveLength(1);
    // Ya no falta nadie: solo queda en qué va y qué contestaron.
    expect(has(wrapper, 'answers')).toBe(true);
    expect(has(wrapper, 'send')).toBe(false);
  });

  it('confirmar guarda qué hacer mientras sin borrar el aviso que se escribía', async () => {
    const wrapper = await mountIt(fault());
    CaseFaultsAPI.confirm.mockResolvedValue(
      fault({ state: 'confirmed', confirmed: true, workaround: 'A mano' })
    );
    await wrapper.setData({ workaround: 'A mano ', text: 'Mi aviso' });
    await wrapper.vm.confirm();

    expect(CaseFaultsAPI.confirm).toHaveBeenCalledWith(7, 'A mano ');
    expect(wrapper.vm.text).toBe('Mi aviso');
    expect(wrapper.vm.canConfirm).toBe(false);
  });

  it('ya corregida, si se sumó alguien, solo se puede avisar', async () => {
    const wrapper = await mountIt(fault({ state: 'fixed', pending: 1 }));
    expect(has(wrapper, 'workaround')).toBe(false);
    expect(has(wrapper, 'send')).toBe(true);
  });

  it('quien solo puede ver el caso no tiene qué guardar', async () => {
    const wrapper = await mountIt(fault({ writable: false }));
    expect(has(wrapper, 'case-fault')).toBe(true);
    expect(has(wrapper, 'confirm')).toBe(false);
    expect(has(wrapper, 'send')).toBe(false);
  });

  it('dice por qué no se pudo', async () => {
    const wrapper = await mountIt(fault());
    CaseFaultsAPI.confirm.mockRejectedValue({
      response: { data: { error: 'muy largo' } },
    });
    await wrapper.vm.confirm();
    expect(emit).toHaveBeenCalledWith('newToastMessage', {
      message: 'muy largo',
    });
    expect(wrapper.emitted().changed).toBeUndefined();
    expect(wrapper.vm.busy).toBe('');
  });
});
