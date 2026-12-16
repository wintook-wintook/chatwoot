import { shallowMount, mount } from '@vue/test-utils';
import TemplateVarRows from './TemplateVarRows.vue';
import EventReminders from './EventReminders.vue';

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
