// «Atención a clientes» — el asistente: áreas con sus ejemplos, lo que se manda y la matriz.
import { shallowMount } from '@vue/test-utils';
import ReadyAgentsAPI from 'dashboard/api/readyAgents';
import CustomersAgentModal from './CustomersAgentModal.vue';

const mountModal = props =>
  shallowMount(CustomersAgentModal, {
    propsData: { show: true, ...props },
    mocks: {
      $t: (x, p) => (p ? `${x} ${JSON.stringify(p)}` : x),
      $te: () => false,
      $store: {
        getters: {
          'agents/getAgents': [],
          'teams/getTeams': [],
          getCurrentUserID: 7,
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

describe('CustomersAgentModal', () => {
  it('nuevo: Soporte, Comercial y Administrativo prendidos con los ejemplos de la matriz; «Otra» apagada', () => {
    const { vm } = mountModal();
    expect(vm.areasOn).toEqual(['support', 'sales', 'admin']);
    const { areas } = vm.payload().settings;
    expect(areas.support.examples_yes).toContain(
      'No puedo enviar una cotización a pedido'
    );
    expect(areas.sales.examples_no).toContain('La cotización no se genera');
    expect(areas.other.on).toBe(false);
    expect(vm.form.settings).toMatchObject({
      human: 'understand_first',
      not_client: 'serve',
    });
  });

  it('los ejemplos vacíos no se mandan y se pueden quitar', () => {
    const { vm } = mountModal();
    vm.removeExample('admin', 'examples_yes', 0);
    vm.addExample('admin', 'examples_yes');
    vm.area('admin').examples_yes.at(-1).text = '  Quiero mi estado de cuenta ';
    vm.addExample('admin', 'examples_yes');
    const { examples_yes: yes } = vm.payload().settings.areas.admin;
    expect(yes).not.toContain('Mi factura tiene mal el RFC');
    expect(yes.at(-1)).toBe('Quiero mi estado de cuenta');
  });

  it('un agente guardado: sus ejemplos mandan (aunque haya quitado todos) y no se puede guardar sin áreas', () => {
    const { vm } = mountModal({
      agent: {
        id: 3,
        name: 'Clientes',
        inbox_ids: [1],
        settings: {
          user_id: 4,
          areas: {
            support: { on: true, examples_yes: [], examples_no: ['Hola'] },
            sales: { on: false },
            admin: { on: false },
          },
        },
      },
    });
    expect(vm.area('support').examples_yes).toEqual([]);
    expect(vm.area('support').examples_no.map(e => e.text)).toEqual(['Hola']);
    expect(vm.canSave).toBeTruthy();
    vm.area('support').on = false;
    expect(vm.canSave).toBeFalsy();
  });

  it('«Probar la matriz» manda lo del asistente y cuenta los aciertos', async () => {
    const spy = vi.spyOn(ReadyAgentsAPI, 'matrix').mockResolvedValue({
      data: {
        rows: [
          {
            example: 'No abre',
            area: 'support',
            kind: 'yes',
            got: 'support',
            ok: true,
          },
          {
            example: 'Una demo',
            area: 'support',
            kind: 'no',
            got: 'support',
            ok: false,
          },
        ],
      },
    });
    const { vm } = mountModal();
    vm.form.name = 'Clientes';
    await vm.runMatrix();
    expect(spy.mock.calls[0][0].settings.areas.support.on).toBe(true);
    expect(vm.matrixOk).toBe(1);
    expect(vm.matrixRow(vm.matrix[1])).toContain('❌');
  });

  // 2026-12-08: lo de Atención a prospectos.
  it('nuevo: modo rápido (agente, qué atiende, qué sabe), Cotizaciones al último y lo sin área a quien lo crea', () => {
    const { vm } = mountModal({ inboxes: [{ id: 3, name: 'WhatsApp' }] });
    expect(vm.steps).toEqual(['agent', 'areas', 'knows']);
    vm.toggleQuick();
    expect(vm.steps[vm.steps.length - 1]).toBe('quote');
    expect(vm.form.settings.user_id).toBe(7);
  });

  it('sin nadie a quien pasarlo (ni el área ni el general) no se guarda', () => {
    const { vm } = mountModal({
      agent: {
        id: 5,
        name: 'Clientes',
        inbox_ids: [1],
        settings: { areas: { support: { on: true } } },
      },
    });
    expect(vm.hasHandoff).toBe(false);
    expect(vm.canSave).toBeFalsy();
    vm.areasOn.forEach(key => {
      vm.area(key).team_id = 2;
    });
    expect(vm.canSave).toBeTruthy();
  });

  it('tipo de cita: uno para todo el agente; con tipo no se piden personas en las áreas y se guarda cómo la ofrece', async () => {
    const wrapper = mountModal({
      agent: {
        id: 5,
        name: 'Clientes',
        inbox_ids: [1],
        settings: {
          user_id: 4,
          appointment_type_id: 9,
          appointment_offer: 'link',
          areas: { support: { on: true, action: 'visit' } },
        },
      },
    });
    const { vm } = wrapper;
    vm.step = 'areas';
    vm.openArea = 'support';
    await vm.$nextTick();
    expect(vm.agendaOn).toBe(true);
    expect(
      wrapper.find('[data-test="customers-appointment-type"]').exists()
    ).toBe(true);
    expect(wrapper.html()).not.toContain('SUPPORT.VISIT_HINT');
    expect(vm.payload().settings).toMatchObject({
      appointment_type_id: 9,
      appointment_offer: 'link',
    });

    vm.form.settings.appointment_type_id = '';
    await vm.$nextTick();
    expect(wrapper.html()).toContain('SUPPORT.VISIT_HINT');
  });
});
