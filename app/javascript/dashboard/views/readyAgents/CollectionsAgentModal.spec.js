// «Cobranza» — el asistente (2026-12-08): modo rápido, cobrador obligatorio y Siguiente / Atrás.
import { shallowMount } from '@vue/test-utils';
import CollectionsAgentModal from './CollectionsAgentModal.vue';

const mountModal = props =>
  shallowMount(CollectionsAgentModal, {
    propsData: { show: true, ...props },
    mocks: {
      $t: (x, p) => (p ? `${x} ${JSON.stringify(p)}` : x),
      $store: {
        getters: {
          'agents/getAgents': [],
          'teams/getTeams': [],
          getCurrentUserID: 7,
          'inboxes/getWhatsAppTemplates': () => [],
        },
        dispatch: vi.fn(),
      },
    },
    stubs: {
      WootModal: true,
      WootModalHeader: true,
      WootButton: true,
      ReadyAgentChat: true,
      FluentIcon: true,
    },
  });

describe('CollectionsAgentModal', () => {
  it('nuevo: modo rápido con lo esencial y el cobrador es quien lo crea', () => {
    const { vm } = mountModal();
    expect(vm.steps).toEqual(['agent', 'channel', 'pay']);
    expect(vm.form.settings.user_id).toBe(7);
    vm.next();
    expect(vm.step).toBe('channel');
    vm.back();
    expect(vm.step).toBe('agent');
    vm.toggleQuick();
    expect(vm.steps).toContain('rules');
  });

  it('sin cobrador ni equipo no se guarda', () => {
    const { vm } = mountModal({
      agent: {
        id: 2,
        name: 'Cobranza',
        channel: { inbox_id: 4 },
        settings: {},
      },
    });
    vm.form.inbox_id = 4;
    expect(vm.hasHandoff).toBe(false);
    expect(vm.canSave).toBe(false);
    vm.form.settings.team_id = 3;
    expect(vm.canSave).toBe(true);
  });
});
