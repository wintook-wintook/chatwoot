// Agentes listos — la configuración: preguntas armadas, objeciones y datos antes de pasarlo.
import { shallowMount } from '@vue/test-utils';
import ReadyAgentModal from './ReadyAgentModal.vue';

const mountModal = props =>
  shallowMount(ReadyAgentModal, {
    propsData: { show: true, ...props },
    mocks: {
      $t: x => x,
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
    stubs: { WootModal: true, WootModalHeader: true, WootButton: true },
  });

describe('ReadyAgentModal', () => {
  it('nuevo: trae unas preguntas de ejemplo que se pueden quitar, cambiar y agregar', () => {
    const { vm } = mountModal();
    expect(vm.form.settings.question_list.map(q => q.text)).toEqual([
      'READY_AGENTS.QUALIFY.need.ASK',
      'READY_AGENTS.QUALIFY.when.ASK',
      'READY_AGENTS.QUALIFY.budget.ASK',
    ]);
    vm.removeQuestion(1);
    vm.form.settings.question_list[0].text = '¿Qué auto buscas?';
    vm.addQuestion();
    vm.form.settings.question_list[2].text = '¿Es para tu familia?';
    vm.addQuestion(); // vacía: no se manda
    expect(vm.payload().settings.question_list).toEqual([
      '¿Qué auto buscas?',
      'READY_AGENTS.QUALIFY.budget.ASK',
      '¿Es para tu familia?',
    ]);
  });

  it('un agente de antes: sus armadas prendidas y sus preguntas propias pasan a la lista', () => {
    const { vm } = mountModal({
      agent: {
        id: 1,
        name: 'Sofi',
        inbox_ids: [1],
        settings: {
          qualify: [
            { key: 'need', on: false, text: '' },
            { key: 'budget', on: true, text: '¿Cuánto pagas?' },
            { key: 'location', on: true, text: '' },
          ],
          questions: 'qué busca',
        },
      },
    });
    expect(vm.form.settings.question_list.map(q => q.text)).toEqual([
      '¿Cuánto pagas?',
      'READY_AGENTS.QUALIFY.location.ASK',
      'qué busca',
    ]);
    const { settings } = vm.payload();
    expect(settings.qualify).toEqual([]);
    expect(settings.questions).toBe('');
  });

  it('respeta lo guardado y no manda objeciones a medias', () => {
    const wrapper = mountModal({
      agent: {
        id: 1,
        name: 'Sofi',
        inbox_ids: [1],
        settings: {
          question_list: ['¿Qué buscas?'],
          objections: [{ objection: 'Está caro', answer: 'Se paga solo' }],
          required_contact: ['email'],
        },
      },
    });
    wrapper.vm.addObjection();
    const { settings } = wrapper.vm.payload();
    expect(settings.question_list).toEqual(['¿Qué buscas?']);
    expect(settings.objections).toEqual([
      { objection: 'Está caro', answer: 'Se paga solo' },
    ]);
    expect(settings.required_contact).toEqual(['email']);
  });
});

describe('ReadyAgentModal · asistente paso a paso', () => {
  it('nuevo: no avanza sin nombre y bandeja; después va paso por paso', () => {
    const wrapper = mountModal({ inboxes: [{ id: 3, name: 'WhatsApp' }] });
    const { vm } = wrapper;
    expect(vm.step).toBe('agent');
    vm.next();
    expect(vm.step).toBe('agent');

    vm.form.name = 'Ana – Facebook';
    vm.toggleInbox(3);
    // 2026-12-08: al crear, modo rápido (nombre y bandejas → qué le pregunta → a quién se lo pasa).
    expect(vm.steps).toEqual(['agent', 'questions', 'qualify']);
    vm.next();
    expect(vm.step).toBe('questions');
    vm.back();
    expect(vm.step).toBe('agent');
    vm.go('qualify');
    expect(vm.isLast).toBe(true);
    vm.toggleQuick(); // «Ver todos los ajustes»
    vm.go('agent');
    vm.next();
    expect(vm.step).toBe('business');
    vm.next(); // después de «Tu empresa», lo principal: qué le pregunta
    expect(vm.step).toBe('questions');
    vm.go('prices'); // «Precios y cotización» va al último
    expect(vm.isLast).toBe(true);
  });

  it('nuevo: el prospecto calificado se le pasa a quien lo crea y sin nadie no se guarda', () => {
    const { vm } = mountModal({ inboxes: [{ id: 3, name: 'WhatsApp' }] });
    vm.form.name = 'Ana';
    vm.toggleInbox(3);
    expect(vm.form.settings.handoff_user_id).toBe(7);
    expect(vm.canSave).toBeTruthy();
    vm.form.settings.handoff_user_id = '';
    expect(vm.hasHandoff).toBe(false);
    expect(vm.canSave).toBe(false);
    vm.form.settings.handoff_team_id = 4;
    expect(vm.canSave).toBeTruthy();
  });

  it('«Qué sabe»: las fuentes de soporte y las vacías van aparte', () => {
    const { vm } = mountModal({
      sources: [
        { key: 'canned_response', name: 'Predefinidas', kind: 'canned' },
        { key: 'google_doc:1', name: 'Precios', kind: 'google_doc' },
        { key: 'discourse:2', name: 'Foro', kind: 'discourse' },
        {
          key: 'google_sheet:3',
          name: 'Autos',
          kind: 'google_sheet',
          empty: true,
        },
      ],
    });
    expect(vm.mainSources.map(s => s.key)).toEqual(['google_doc:1']);
    expect(vm.supportSources.map(s => s.key)).toEqual(['discourse:2']);
    expect(vm.emptySources.map(s => s.key)).toEqual(['google_sheet:3']);
    expect(vm.priceOptions.map(o => o.value)).not.toContain('google_sheet:3');
  });

  it('al editar se puede saltar a cualquier paso', () => {
    const wrapper = mountModal({
      agent: { id: 1, name: 'Sofi', inbox_ids: [1], settings: {} },
    });
    wrapper.vm.go('qualify'); // objeciones y «qué hace» van en «Al calificar»
    expect(wrapper.vm.step).toBe('qualify');
  });

  it('manda el nombre que ve el cliente y las indicaciones', () => {
    const wrapper = mountModal({
      agent: {
        id: 1,
        name: 'Prospectos FB',
        display_name: 'Sofi',
        inbox_ids: [1],
        settings: { instructions: 'Sé breve' },
      },
    });
    const payload = wrapper.vm.payload();
    expect(payload.display_name).toBe('Sofi');
    expect(payload.settings.instructions).toBe('Sé breve');
  });
});

describe('ReadyAgentModal · cómo platica', () => {
  it('nuevo: vienen las recomendadas y se mandan con las respuestas', () => {
    const { vm } = mountModal();
    vm.toggleQuick(); // todos los ajustes
    expect(vm.steps).toContain('talk');
    const { settings } = vm.payload();
    expect(settings).toMatchObject({
      doubts: 'answer',
      not_found: 'advisor',
      off_topic: 'redirect',
      human: 'finish_first',
    });
  });

  it('si no contesta dudas, «Qué sabe», «no encontró» y «fuera de tema» no aplican', () => {
    const { vm } = mountModal();
    vm.form.settings.doubts = 'defer';
    expect(vm.answersDoubts).toBe(false);
    expect(vm.ruleOff('not_found')).toBe(true);
    expect(vm.ruleOff('off_topic')).toBe(true);
    expect(vm.ruleOff('human')).toBe(false);
  });

  it('un agente con opciones de antes pasa a las recomendadas', () => {
    const { vm } = mountModal({
      agent: {
        id: 1,
        name: 'Sofi',
        inbox_ids: [1],
        settings: { not_found: 'handoff', off_topic: 'discard' },
      },
    });
    expect(vm.form.settings).toMatchObject({
      not_found: 'advisor',
      off_topic: 'redirect',
      human: 'finish_first',
    });
  });
});

describe('ReadyAgentModal · bienvenida y orden de preguntas', () => {
  it('sube y baja preguntas; el orden se manda tal cual', () => {
    const { vm } = mountModal();
    vm.moveQuestion(2, -1);
    vm.moveQuestion(0, -1); // la primera no sube más
    expect(vm.payload().settings.question_list).toEqual([
      'READY_AGENTS.QUALIFY.need.ASK',
      'READY_AGENTS.QUALIFY.budget.ASK',
      'READY_AGENTS.QUALIFY.when.ASK',
    ]);
  });

  it('manda la bienvenida con las respuestas', () => {
    const { vm } = mountModal();
    vm.form.settings.welcome = '¡Hola! Soy Ana';
    expect(vm.payload().settings.welcome).toBe('¡Hola! Soy Ana');
  });
});

describe('ReadyAgentModal · productos y precios', () => {
  const sources = [
    { key: 'canned_response', kind: 'canned', name: 'Respuestas predefinidas' },
    {
      key: 'catalog',
      kind: 'catalog',
      name: 'Catálogo de productos',
      about: '3 productos',
    },
    {
      key: 'google_sheet:7',
      kind: 'google_sheet',
      name: 'Precios',
      sheet_mode: 'faq',
    },
  ];

  it('nuevo con catálogo: los precios están en el catálogo; ofrece catálogo, hojas, predefinidas o no dar precios', () => {
    const { vm } = mountModal({ sources });
    expect(vm.form.settings.price_source).toBe('catalog');
    expect(vm.priceOptions.map(o => o.value)).toEqual([
      'catalog',
      'google_sheet:7',
      'canned',
      'none',
    ]);
    expect(vm.otherSources.map(s => s.key)).toEqual(['google_sheet:7']);
  });

  it('una hoja en modo preguntas frecuentes avisa que la pase a «Datos»', () => {
    const { vm } = mountModal({ sources });
    vm.form.settings.price_source = 'google_sheet:7';
    expect(vm.priceSheetFaq).toBe(true);
  });

  it('un agente de antes con la casilla del catálogo queda en el catálogo', () => {
    const { vm } = mountModal({
      sources,
      agent: {
        id: 1,
        name: 'Sofi',
        inbox_ids: [1],
        settings: { business_use_catalog: true },
      },
    });
    expect(vm.form.settings.price_source).toBe('catalog');
  });

  // 2026-12-10: al calificar, las acciones aparte de «¿lo pasa a una persona?», y los mensajes finales.
  it('nuevo: nace apagado, sin acciones, lo pasa a una persona y con los mensajes finales por omisión', () => {
    const { vm } = mountModal({
      welcomeDefault: '¡Hola {{contacto}}!',
      closingDefaults: {
        qualified: '¡Gracias, {{contacto}}!',
        handoff: 'Claro.',
      },
    });
    expect(vm.form.enabled).toBe(false);
    expect(vm.form.settings).toMatchObject({
      welcome: '¡Hola {{contacto}}!',
      qualify_actions: [],
      qualify_handoff: true,
      closing_message: '¡Gracias, {{contacto}}!',
      handoff_message: 'Claro.',
      discard_message: '',
    });
  });

  it('un agente de antes (solo objective) se lee igual que funcionaba', () => {
    const read = objective =>
      mountModal({
        agent: { id: 1, name: 'Sofi', inbox_ids: [1], settings: { objective } },
      }).vm.form.settings;
    expect(read('handoff')).toMatchObject({
      qualify_actions: [],
      qualify_handoff: true,
    });
    expect(read('collect')).toMatchObject({
      qualify_actions: [],
      qualify_handoff: true,
    });
    expect(read('opportunity')).toMatchObject({
      qualify_actions: ['opportunity'],
      qualify_handoff: false,
    });
    expect(read('appointment')).toMatchObject({
      qualify_actions: ['appointment'],
      qualify_handoff: false,
    });
  });

  it('crear oportunidad y agendar, y pasarlo: se manda junto, con el objective de antes para lo que aún lo lee', () => {
    const { vm } = mountModal();
    vm.toggleAction('opportunity');
    vm.toggleAction('appointment');
    expect(vm.appointment).toBe(true);
    const { settings } = vm.payload();
    expect(settings).toMatchObject({
      qualify_actions: ['opportunity', 'appointment'],
      qualify_handoff: true,
      objective: 'appointment',
    });
  });

  it('«Así le llega»: llena las variables y quita la frase que no aplica', () => {
    const { vm } = mountModal();
    vm.form.display_name = 'Eduart';
    const text =
      '¡Gracias, {{contacto}}! Tu cita quedó para el {{cita}}. {{asesor}} te escribe {{cuando}}.';
    expect(vm.closingPreview(text)).toBe(
      '¡Gracias, Pedro! Ana te escribe en un momento.'
    );
    vm.toggleAction('appointment');
    expect(vm.closingPreview(text)).toContain(
      'Tu cita quedó para el jueves 12 de diciembre a las 10:00.'
    );
  });

  describe('Inventario de unidades en «Qué sabe»', () => {
    const catalog = { key: 'catalog', kind: 'catalog', name: 'Catálogo' };
    const modal = (settings, extra = {}, list = []) => {
      const wrapper = mountModal({
        sources: list,
        agent: { id: 1, name: 'Sofi', inbox_ids: [1], settings, ...extra },
      });
      wrapper.setData({
        step: 'knows',
        unitTypes: [{ id: 1, plural_name: 'Autos', available_count: 61 }],
      });
      return wrapper;
    };

    it('sin otra fuente de productos, de ahí salen también los precios; al quitarlo, regresa', async () => {
      const { vm } = modal({ price_source: 'canned' });
      vm.toggleUnits();
      expect(vm.payload().settings.price_source).toBe('units');
      expect(vm.unitsOn).toBe(true);
      vm.toggleUnits();
      expect(vm.payload().settings.price_source).toBe('canned');
      expect(vm.unitsOn).toBe(false);
    });

    it('con Catálogo, va además y no lo cambia', () => {
      const { vm } = modal({ price_source: 'catalog' }, {}, [catalog]);
      vm.toggleUnits();
      expect(vm.payload().settings).toMatchObject({
        price_source: 'catalog',
        units_too: true,
      });
      vm.toggleUnits();
      expect(vm.payload().settings).toMatchObject({
        price_source: 'catalog',
        units_too: false,
      });
    });

    it('«no doy precios»: las ofrece sin dar el precio', () => {
      const { vm } = modal({ price_source: 'none' });
      vm.toggleUnits();
      expect(vm.payload().settings).toMatchObject({
        price_source: 'units',
        price_flow: 'none',
        price_mode: 'advisor',
      });
    });

    it('si su hoja ya no existe lo avisa, y al marcar el Inventario queda arreglado', async () => {
      const gone = 'google_sheet:9';
      const wrapper = modal(
        { price_source: gone },
        { sources: ['canned_response', gone], missing_sources: [gone] }
      );
      await wrapper.vm.$nextTick();
      expect(wrapper.find('[data-test=missing-sources]').exists()).toBe(true);
      expect(wrapper.vm.priceSourceGone).toBe(true);
      await wrapper.find('[data-test=source-units]').trigger('change');
      const payload = wrapper.vm.payload();
      expect(payload.settings.price_source).toBe('units');
      expect(payload.sources).toEqual(['canned_response']);
    });

    it('un agente que no lo usa no cambia nada al abrirlo y guardar', () => {
      const { vm } = modal({ price_source: 'catalog' }, {}, [catalog]);
      expect(vm.payload().settings.units_too).toBeFalsy();
      expect(vm.payload().settings.price_source).toBe('catalog');
    });
  });
});
