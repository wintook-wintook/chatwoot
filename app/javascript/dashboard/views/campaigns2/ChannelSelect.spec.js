import { shallowMount } from '@vue/test-utils';
import { useAlert } from 'dashboard/composables';
import ChannelSelect from './ChannelSelect.vue';

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

// Módulo «Agentes de IA» (2026-12-16): sin él, WhatsApp no se elige y solo avisa; el correo, sin límite.
const inboxes = [
  { id: 1, name: 'Ventas', channel_type: 'Channel::Whatsapp' },
  { id: 2, name: 'Correo', channel_type: 'Channel::Email' },
];

const mount = (aiAgents, role = 'agent') =>
  shallowMount(ChannelSelect, {
    propsData: { inboxes, value: '' },
    mocks: {
      $t: key => key,
      $store: {
        getters: {
          getCurrentAccountId: 3,
          getCurrentRole: role,
          'accounts/hasCapability': () => aiAgents,
        },
      },
    },
  });

describe('ChannelSelect', () => {
  beforeEach(() => useAlert.mockClear());

  it('sin el módulo, WhatsApp sale con candado y al elegirlo solo avisa', async () => {
    const w = mount(false);
    expect(w.findAll('option').at(1).text()).toContain('🔒');
    await w.find('select').setValue('1');
    expect(w.emitted('input')).toBeFalsy();
    expect(useAlert).toHaveBeenCalledWith('CAMPAIGNS2.CHANNEL.MODULE_ASK');
  });

  it('sin el módulo, el correo se elige normal', async () => {
    const w = mount(false, 'administrator');
    expect(w.findAll('option').at(2).text()).not.toContain('🔒');
    await w.find('select').setValue('2');
    expect(w.emitted('input')[0]).toEqual([2]);
    expect(useAlert).not.toHaveBeenCalled();
  });

  it('con el módulo, WhatsApp como siempre', async () => {
    const w = mount(true);
    await w.find('select').setValue('1');
    expect(w.emitted('input')[0]).toEqual([1]);
  });
});
