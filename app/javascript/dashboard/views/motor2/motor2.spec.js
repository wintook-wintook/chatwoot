// Motor 2.0 — la ficha en la pantalla ↔ la API, y el probador con lo que hizo el agente.
import { shallowMount } from '@vue/test-utils';
import Motor2AgentsAPI from 'dashboard/api/motor2Agents';
import { fromAgent, toPayload, missingFields, emptyForm } from './agentForm';
import Tester from './Tester.vue';
import SectionAgent from './SectionAgent.vue';

vi.mock('dashboard/api/motor2Agents', () => ({
  default: {
    test: vi.fn(),
    formOptions: vi.fn().mockResolvedValue({ data: {} }),
    convertible: vi
      .fn()
      .mockResolvedValue({ data: [{ id: 3, name: 'Viejo' }] }),
  },
}));

const agent = {
  id: 7,
  name: 'Becas',
  customer_display_name: 'Sofi',
  objective: 'Inscribir alumnos',
  inbox_id: 3,
  attempts: 2,
  whatsapp_templates: ['hola'],
  calendar_integration_ids: [5],
  file_rules: { brochure: { ask: true } },
  motor2: {
    tone: 'usted',
    instructions: 'Habla de carreras',
    sources: ['canned_response'],
    skills: { offers: { on: true, steps: [{ text: 'Beca 20%' }] } },
  },
};

describe('agentForm', () => {
  it('lo de la API llega a la pantalla con todas las habilidades y regresa igual', () => {
    const form = fromAgent(agent);
    expect(form.channel).toMatchObject({ inboxId: 3, attempts: 2 });
    expect(form.motor2.skills.offers.steps[0].text).toBe('Beca 20%');
    expect(form.motor2.skills.handoff.on).toBe(true);
    const payload = toPayload(form);
    expect(payload).toMatchObject({
      inbox_id: 3,
      attempts: 2,
      calendar_integration_ids: [5],
      file_rules: { brochure: { ask: true } },
    });
    expect(payload.motor2.instructions).toBe('Habla de carreras');
  });

  it('pide nombre y objetivo', () => {
    expect(missingFields(emptyForm())).toEqual(['name', 'objective']);
  });

  it('«Prendido» y sus bandejas van y regresan, y prendido pide al menos una', () => {
    const form = fromAgent({
      ...agent,
      attending: true,
      attend_inbox_ids: [3, 4],
    });
    expect(toPayload(form)).toMatchObject({
      attending: true,
      attend_inbox_ids: [3, 4],
    });
    expect(missingFields(form)).toEqual([]);
    expect(missingFields({ ...form, attendInboxIds: [] })).toEqual(['inboxes']);
  });
});

describe('SectionAgent › Prendido', () => {
  const mountSection = (props = {}) =>
    shallowMount(SectionAgent, {
      propsData: {
        value: fromAgent(agent),
        templateId: 7,
        options: {
          inboxes: [
            { id: 3, name: 'Web' },
            { id: 4, name: 'Telegram' },
          ],
          attended: [
            { id: 7, name: 'Becas', inbox_ids: [3] },
            { id: 9, name: 'Otro', inbox_ids: [4] },
          ],
        },
        ...props,
      },
      mocks: { $t: key => key },
    });

  it('al prenderlo empieza con la bandeja de su canal', async () => {
    const wrapper = mountSection();
    await wrapper.find('input[type="checkbox"]').setChecked(true);
    expect(wrapper.emitted().input[0][0]).toMatchObject({
      attending: true,
      attendInboxIds: [3],
    });
  });

  it('la bandeja que atiende otro agente no se puede elegir; la suya sí', () => {
    const buttons = mountSection().findAll('[data-test="attendance"] button');
    expect(buttons.at(0).attributes('disabled')).toBeUndefined();
    expect(buttons.at(1).attributes('disabled')).toBeDefined();
  });

  it('un agente de función no lo enseña', () => {
    const wrapper = mountSection({ canAttend: false });
    expect(wrapper.find('[data-test="attendance"]').exists()).toBe(false);
  });
});

describe('Tester', () => {
  const mountTester = () =>
    shallowMount(Tester, {
      propsData: { templateId: 7, payload: () => ({}) },
      mocks: {
        $t: (key, args) => (args ? `${key} ${JSON.stringify(args)}` : key),
      },
      stubs: { WootButton: true },
    });

  it('manda la plática y la memoria, y enseña qué fuente consultó', async () => {
    Motor2AgentsAPI.test.mockResolvedValue({
      data: {
        reply: 'La colegiatura es de $4,200',
        state: { offer_step: 1 },
        trace: {
          sources: [{ name: 'Precios', found: ['Derecho: $4,200'] }],
          events: [{ kind: 'oferta', text: 'escalón 1 de 2' }],
        },
        files: [],
      },
    });
    const wrapper = mountTester();
    wrapper.vm.draft = '¿Cuánto cuesta?';
    await wrapper.vm.send();

    expect(Motor2AgentsAPI.test).toHaveBeenCalledWith(
      expect.objectContaining({
        id: 7,
        messages: [{ role: 'user', content: '¿Cuánto cuesta?' }],
        state: {},
      })
    );
    expect(wrapper.vm.state).toEqual({ offer_step: 1 });
    const lines = wrapper.vm.lines(wrapper.vm.chat[1]);
    expect(lines.map(l => l.icon)).toEqual(['📚', '🧩']);
    expect(lines[0].detail).toEqual(['Derecho: $4,200']);
  });

  it('«Probar de nuevo» vuelve a contestar el mismo mensaje del cliente', async () => {
    Motor2AgentsAPI.test.mockResolvedValue({
      data: { reply: 'Otra', trace: {} },
    });
    const wrapper = mountTester();
    wrapper.vm.chat = [
      { role: 'user', content: 'Hola' },
      { role: 'assistant', content: 'Mala' },
      { role: 'trainer', content: 'Ya lo corregí' },
    ];
    await wrapper.vm.retryLast();
    expect(Motor2AgentsAPI.test).toHaveBeenLastCalledWith(
      expect.objectContaining({ messages: [{ role: 'user', content: 'Hola' }] })
    );
    expect(wrapper.vm.chat[3]).toMatchObject({ content: 'Otra', again: true });
  });
});

describe('las secciones de la ficha compilan y pintan con una ficha vacía', () => {
  const mocks = {
    $t: key => key,
    $te: () => false,
    $route: { params: {}, query: {} },
    $store: { getters: {}, dispatch: vi.fn() },
  };
  const sections = import.meta.glob('./Section*.vue', { eager: true });

  it('la página de un agente nuevo ofrece pasar uno 1.0 a 2.0', async () => {
    Motor2AgentsAPI.formOptions.mockResolvedValue({ data: {} });
    Motor2AgentsAPI.convertible.mockResolvedValue({
      data: [{ id: 3, name: 'Viejo' }],
    });
    const { default: AgentPage } = await import('./AgentPage.vue');
    const wrapper = shallowMount(AgentPage, { mocks });
    await new Promise(r => {
      setTimeout(r);
    });
    expect(wrapper.vm.convertible).toEqual([{ id: 3, name: 'Viejo' }]);
    expect(wrapper.html()).toContain('MOTOR2.CONVERT.TITLE');
  });
  Object.entries(sections).forEach(([path, mod]) => {
    it(path, () => {
      const wrapper = shallowMount(mod.default, {
        propsData: { value: emptyForm(), options: {}, templateId: null },
        mocks,
      });
      expect(wrapper.html()).toBeTruthy();
    });
  });
});

// El webpack del proyecto no entiende `??` ni `?.` dentro de las plantillas: la página no carga.
describe('plantillas sin operadores que el webpack no lee', () => {
  const files = import.meta.glob(
    [
      './*.vue',
      '../../components/widgets/conversation/bubble/Motor2Feedback.vue',
    ],
    {
      eager: true,
      as: 'raw',
    }
  );
  Object.entries(files).forEach(([path, source]) => {
    it(path, () => {
      const template = source.slice(source.indexOf('<template>'));
      expect(template).not.toMatch(/\?\?|\?\./);
    });
  });
});
