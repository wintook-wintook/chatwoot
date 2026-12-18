import { shallowMount, mount } from '@vue/test-utils';
import TemplateVarRows from './TemplateVarRows.vue';
import EventReminders from './EventReminders.vue';
import LastCall from './LastCall.vue';
import AppointmentReminder from './AppointmentReminder.vue';

// 2026-12-16: en «Antes del evento» y «Si contestó y luego se calla» se elige de dónde sale cada variable.
const tpl = { name: 'aviso_evento', body: 'Hola {{1}}, {{2}} en {{3}}' };
const rows = rules =>
  shallowMount(TemplateVarRows, {
    propsData: {
      template: tpl,
      rules,
      sources: ['contact_first_name', 'event_place', 'ai', 'text'],
      samples: { contact_first_name: 'Mario', event_place: 'Hotel Fiesta' },
      guess: (variable, index) => (index === 0 ? 'contact_first_name' : 'ai'),
    },
    mocks: { $t: key => key },
  });

describe('Variables de una plantilla', () => {
  it('sin reglas arranca con la idea de inicio y la guarda', () => {
    const w = rows({});
    expect(w.emitted('update:rules')[0][0]).toEqual({
      1: { source: 'contact_first_name', text: '' },
      2: { source: 'ai', text: '' },
      3: { source: 'ai', text: '' },
    });
    expect(w.findAll('select').length).toBe(3);
  });

  it('cambiar el origen y el texto fijo, con su vista previa', async () => {
    const full = {
      1: { source: 'contact_first_name', text: '' },
      2: { source: 'text', text: '' },
      3: { source: 'event_place', text: '' },
    };
    const w = rows(full);
    expect(w.emitted('update:rules')).toBeFalsy();
    expect(w.text()).toContain('Hola Mario, [2] en Hotel Fiesta');
    expect(w.find('[data-test=var-empty]').exists()).toBe(true);

    await w.find('input').setValue('mañana');
    expect(w.emitted('update:rules')[0][0][2]).toEqual({
      source: 'text',
      text: 'mañana',
    });
    await w.findAll('select').at(2).setValue('ai');
    expect(w.emitted('update:rules')[1][0][3].source).toBe('ai');
  });
});

describe('Antes del evento', () => {
  it('al elegir plantilla salen sus variables y se guardan en reminders.template_vars', () => {
    const w = mount(EventReminders, {
      propsData: {
        brief: { reminders: { template: 'aviso_evento' } },
        isWhatsapp: true,
        templates: ['aviso_evento'],
        templateObjects: [
          { name: 'aviso_evento', body: 'Hola {{1}}, {{liga}} {{2}}' },
        ],
        event: { name: 'Lanzamiento', meeting_url: 'https://zoom.us/j/1' },
      },
      mocks: { $t: key => key },
      stubs: { MessageChoice: true, TemplateEye: true },
    });
    expect(w.find('[data-test=template-vars]').exists()).toBe(true);
    const brief = w.emitted('update:brief')[0][0];
    expect(brief.reminders.template_vars.aviso_evento).toEqual({
      1: { source: 'contact_first_name', text: '' },
      liga: { source: 'event_link', text: '' },
      2: { source: 'ai', text: '' },
    });
    expect(brief.reminders.template).toBe('aviso_evento');
  });
});

// 2026-12-17: lo mismo en «Último aviso» y «Antes de su cita» (Conseguir prospectos, Vender productos y Reactivar).
describe('Los avisos con plantilla', () => {
  const body = 'Hola {{1}}, {{oferta}} {{cuando}} {{liga}} {{5}}';
  const notice = (component, brief, extra = {}) =>
    mount(component, {
      propsData: {
        brief,
        isWhatsapp: true,
        templates: ['aviso'],
        templateObjects: [
          { name: 'aviso', body },
          { name: 'sin_variables', body: 'Hola' },
        ],
        ...extra,
      },
      mocks: {
        $t: key => key,
        $route: { params: { accountId: 1 } },
        $store: { getters: { 'accounts/hasCapability': () => false } },
      },
      stubs: { MessageChoice: true, TemplateEye: true },
    });

  it('Último aviso: salen sus variables y se guardan en last_call', async () => {
    const w = notice(LastCall, {
      valid_until: '2026-12-20',
      offer_what: 'Clima',
      last_call: { template: 'aviso' },
    });
    const saved = w.emitted('update:brief')[0][0].last_call;
    expect(saved.template).toBe('aviso');
    const sources = Object.values(saved.template_vars.aviso).map(r => r.source);
    expect(sources.sort()).toEqual(
      [
        'contact_first_name',
        'offer_what',
        'notice_when',
        'campaign_link',
        'ai',
      ].sort()
    );
    await w.setProps({
      brief: {
        valid_until: '2026-12-20',
        last_call: { template: 'sin_variables' },
      },
    });
    expect(w.find('[data-test=template-vars]').exists()).toBe(false);
  });

  it('Antes de su cita: con los datos de la cita', () => {
    const w = notice(
      AppointmentReminder,
      { appointment_reminder: { template: 'aviso' } },
      { attend: { settings: {} } }
    );
    const saved = w.emitted('update:brief')[0][0].appointment_reminder;
    expect(saved.template_vars.aviso.cuando.source).toBe('appointment_date');
    expect(saved.template_vars.aviso.liga.source).toBe('appointment_link');
    const options = w.findAll('select').at(1).findAll('option');
    expect(options.wrappers.map(o => o.element.value)).toContain(
      'appointment_with'
    );
  });
});
