import { mount } from '@vue/test-utils';
import LaunchPlan from './LaunchPlan.vue';
import LaunchChecklist from './LaunchChecklist.vue';
import CommunicateKnows from './CommunicateKnows.vue';
import CampaignCompany from './CampaignCompany.vue';
import NotFoundRule from './NotFoundRule.vue';
import CampaignBasics from './CampaignBasics.vue';
import StartDate from './StartDate.vue';
import RepeatDate from './RepeatDate.vue';
import RepeatPlan from './RepeatPlan.vue';

vi.mock('dashboard/api/aiVoice', () => ({
  default: {
    get: () =>
      Promise.resolve({
        data: {
          voice: { tone: 'formal', style: 'Breve' },
          business: { fixed: { what: 'Grúas' } },
        },
      }),
  },
}));

// Comunicar con el orden de los Agentes listos: cuándo sale arriba, lo que falta con «Corregir» y cada repetición con su
// fecha en su tarjeta.
const mocks = {
  $t: (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key),
};
const stubs = { FluentIcon: true };
const form = {
  start: 'now',
  scheduled_for: '',
  ends_at: '',
  respect_working_hours: true,
  daily_cap: '',
  brief: { rest_days: 0 },
};
const plan = propsData =>
  mount(LaunchPlan, {
    propsData: { form, checked: true, ...propsData },
    mocks,
    stubs,
  });

describe('Campaña Comunicar: orden nuevo', () => {
  it('dice cuándo sale de verdad y, si es por el horario, cómo hacer que salga ya', async () => {
    const wrapper = plan({ sends: 'lunes 14/12 a las 9:00', count: 240 });
    const title = wrapper.find('[data-test="launch-when"]').text();
    expect(title).toContain('lunes 14/12 a las 9:00');
    expect(title).toContain('240');
    expect(wrapper.find('[data-test="launch-held"]').exists()).toBe(true);

    await wrapper.find('[data-test="working-hours"]').setChecked(false);
    expect(wrapper.emitted('update:form')[0][0].respect_working_hours).toBe(
      false
    );
    expect(plan({ sends: '' }).text()).toContain('SENDS_NOW');
  });

  it('el primer mensaje pide su fecha solo si sale después', async () => {
    const now = mount(StartDate, { propsData: { start: 'now' }, mocks });
    expect(now.find('[type="datetime-local"]').exists()).toBe(false);
    await now.find('[value="later"]').setChecked();
    expect(now.emitted('change')[0][0]).toEqual({ start: 'later' });

    const later = mount(StartDate, {
      propsData: { start: 'later', at: '2027-01-13T09:00' },
      mocks,
    });
    expect(later.find('[type="datetime-local"]').element.value).toBe(
      '2027-01-13T09:00'
    );
  });

  it('en modo rápido no salen los límites', () => {
    const limits = '[data-test="launch-limits"]';
    expect(plan({ quick: true }).find(limits).exists()).toBe(false);
    expect(plan({ quick: false }).find(limits).exists()).toBe(true);
  });

  it('la revisión pone primero lo rojo y «Corregir» lleva a su paso', async () => {
    const wrapper = mount(LaunchChecklist, {
      propsData: {
        items: [
          { key: 'seller', level: 'ok', text: 'Bien' },
          { key: 'relay', level: 'warning', text: 'Sin persona' },
          { key: 'audience', level: 'error', text: 'Elige a quién' },
          { key: 'ai', level: 'warning', text: 'Sin IA' },
        ],
        stepOf: key => ({ audience: 'audience', relay: 'replies' })[key] || '',
        stepNames: { audience: 'A quién', replies: 'Cómo platica' },
      },
      mocks,
      stubs,
    });
    const rows = wrapper.findAll('li').wrappers.map(w => w.text());
    expect(rows[0]).toContain('Elige a quién');
    expect(wrapper.text()).not.toContain('Bien');
    expect(wrapper.find('[data-test="fix-ai"]').exists()).toBe(false);
    await wrapper.find('[data-test="fix-audience"]').trigger('click');
    expect(wrapper.emitted('go')[0]).toEqual(['audience', 'audience']);
  });

  it('la repetición guarda el momento exacto de la hora local', async () => {
    const at = new Date(2027, 0, 13, 9, 0).toISOString();
    const wrapper = mount(RepeatDate, { propsData: { at }, mocks });
    const input = wrapper.find('input');
    expect(input.element.value).toBe('2027-01-13T09:00');
    input.element.value = '2027-01-14T10:30';
    await input.trigger('change');
    expect(wrapper.emitted('change')[0][0]).toBe(
      new Date(2027, 0, 14, 10, 30).toISOString()
    );
  });

  it('«a quién le llegan» sale hasta que hay repeticiones, y se agregan hasta 4', () => {
    const make = count => mount(RepeatPlan, { propsData: { count }, mocks });
    expect(make(0).find('[data-test="repeat-to"]').exists()).toBe(false);
    expect(make(2).find('[data-test="repeat-to"]').exists()).toBe(true);
    expect(make(4).find('[data-test="repeat-add"]').exists()).toBe(false);
  });

  it('«La campaña» junta el nombre, por dónde sale y qué comunicas', async () => {
    const wrapper = mount(CampaignBasics, {
      propsData: {
        inboxes: [{ id: 3, name: 'Ventas', channel_type: 'Channel::Whatsapp' }],
      },
      mocks,
    });
    await wrapper.find('[data-test="campaign-what"]').setValue('Navidad');
    expect(wrapper.emitted('update:what')[0]).toEqual(['Navidad']);
    const select = wrapper.find('[data-test="channel"] select');
    await select.setValue('3');
    expect(wrapper.emitted('update:inboxId')[0]).toEqual([3]);
  });

  it('Comunicar ya no pide «Qué comunicas»: bajo el nombre dice que así se nombra en los mensajes', () => {
    const wrapper = mount(CampaignBasics, {
      propsData: { noWhat: true, nameHint: 'Así se nombra en los mensajes' },
      mocks,
    });
    expect(wrapper.find('[data-test="campaign-what"]').exists()).toBe(false);
    expect(wrapper.text()).toContain('Así se nombra en los mensajes');
  });

  it('«Qué sabe» es la información y las respuestas predefinidas, nada más', async () => {
    const make = canned =>
      mount(CommunicateKnows, {
        propsData: { brief: { facts: { notice: 'Cerramos el 25' } }, canned },
        mocks: { ...mocks, $route: { params: { accountId: 1 } } },
      });
    const wrapper = make('3 respuestas: horario, envíos');
    expect(wrapper.find('[data-test="canned"]').text()).toContain('horario');
    await wrapper.find('textarea').setValue('Cerramos el 25 y el 1');
    expect(wrapper.emitted('update:brief')[0][0].facts.notice).toBe(
      'Cerramos el 25 y el 1'
    );
    expect(make('').text()).toContain('NO_CANNED');
  });

  it('si no sabe algo, de entrada lo pasa a una persona', async () => {
    const wrapper = mount(NotFoundRule, { mocks });
    expect(wrapper.find('[value="handoff"]').element.checked).toBe(true);
    await wrapper.find('[value="silent"]').setChecked();
    expect(wrapper.emitted('input')[0]).toEqual(['silent']);
  });

  it('los límites traen calentar el dominio solo en correo y la espera solo si entran por automatización', () => {
    const has = (props, key) =>
      plan(props).find(`[data-test="${key}"]`).exists();
    expect(has({ isEmail: true }, 'warmup')).toBe(true);
    expect(has({ isEmail: false }, 'warmup')).toBe(false);
    expect(has({ continuous: true }, 'delay')).toBe(true);
    expect(has({ continuous: false }, 'delay')).toBe(false);
  });

  it('«Tu empresa» es una sola pregunta: distinto arranca con lo de la empresa y regresar lo borra', async () => {
    const make = settings =>
      mount(CampaignCompany, {
        propsData: { value: { display_name: 'Ana', settings } },
        mocks: {
          ...mocks,
          $te: () => true,
          $route: { params: { accountId: 1 } },
        },
      });
    const wrapper = make({ tone: 'empresa', voice_mode: 'company' });
    await new Promise(resolve => {
      setTimeout(resolve);
    });
    expect(wrapper.find('[data-test="company-summary"]').text()).toContain(
      'Grúas'
    );
    await wrapper.find('[value="own"]').setChecked();
    const own = wrapper.emitted('input')[0][0];
    expect(own.display_name).toBe('Ana');
    expect(own.settings).toMatchObject({
      tone: 'formal',
      voice_mode: 'own',
      business_mode: 'own',
      business_what: 'Grúas',
    });
    expect(own.settings.voice.style).toBe('Breve');

    const back = make(own.settings);
    expect(back.find('[data-test="company-summary"]').exists()).toBe(false);
    await back.find('[value="company"]').setChecked();
    expect(back.emitted('input')[0][0].settings).toMatchObject({
      tone: 'empresa',
      voice_mode: 'company',
      voice: {},
      business_what: '',
    });
  });
});
