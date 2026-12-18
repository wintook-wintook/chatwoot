import { shallowMount } from '@vue/test-utils';
import LeadOptions from './LeadOptions.vue';

const types = [
  { id: 8, name: 'Venta' },
  { id: 9, name: 'Proyecto' },
];
const mount = (value, props = {}) =>
  shallowMount(LeadOptions, {
    propsData: { value, types, users: [{ id: 3, name: 'Ana' }], ...props },
    mocks: { $t: key => key },
    stubs: { FluentIcon: true },
  });
const last = w => w.emitted('input').pop()[0];

describe('LeadOptions', () => {
  it('una campaña de antes: las dos casillas apagadas y sin nada más', () => {
    const w = mount(null);
    expect(w.find('[data-test=lead-ask]').element.checked).toBe(false);
    expect(w.find('[data-test=lead-opportunity]').element.checked).toBe(false);
    expect(w.find('[data-test=lead-question]').exists()).toBe(false);
    expect(w.find('[data-test=lead-type]').exists()).toBe(false);
  });

  it('preguntas: se escriben, se agregan hasta 4 y se quitan', async () => {
    const w = mount({ ask: true, questions: ['¿Qué?', '', 'c'] });
    const second = w.findAll('[data-test=lead-question]').at(1);
    second.element.value = '¿Cuándo?';
    await second.trigger('input');
    expect(last(w).questions).toEqual(['¿Qué?', '¿Cuándo?', 'c']);
    await w.find('[data-test=lead-question-add]').trigger('click');
    expect(last(w).questions).toHaveLength(4);
    await w.find('[data-test=lead-question-remove]').trigger('click');
    expect(last(w).questions).toEqual(['', 'c']);
    await w.setProps({ value: { ask: true, questions: ['a', 'b', 'c', 'd'] } });
    expect(w.find('[data-test=lead-question-add]').exists()).toBe(false);
  });

  it('sin ninguna escrita lo avisa', () => {
    expect(
      mount({ ask: true, questions: [] })
        .find('[data-test=lead-no-questions]')
        .exists()
    ).toBe(true);
  });

  it('oportunidad: tipo y vendedor; sin tipos de venta no se puede marcar', async () => {
    const w = mount({ opportunity: true });
    expect(w.find('[data-test=lead-type]').element.value).toBe('8');
    await w.find('[data-test=lead-seller]').setValue('3');
    expect(last(w)).toEqual({ opportunity: true, user_id: 3 });
    expect(
      mount(null, { types: [] })
        .find('[data-test=lead-opportunity]')
        .attributes('disabled')
    ).toBe('disabled');
  });
});
