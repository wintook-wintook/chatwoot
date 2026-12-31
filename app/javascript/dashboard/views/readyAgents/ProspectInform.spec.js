import { shallowMount } from '@vue/test-utils';
import ProspectInform from './ProspectInform.vue';

// 2026-12-30: atender sin calificar. Todo apagado de fábrica.
describe('ProspectInform', () => {
  const mount = (value, part) =>
    shallowMount(ProspectInform, {
      propsData: { value, part },
      mocks: { $t: key => key },
    });
  const last = wrapper => wrapper.emitted('input').pop()[0];

  it('«solo informar» viene apagado y se prende y apaga', async () => {
    const wrapper = mount({ name: 'x' }, 'mode');
    const box = wrapper.find('[data-test="attend-mode"]');
    expect(box.element.checked).toBe(false);
    await box.setChecked(true);
    expect(last(wrapper)).toEqual({ name: 'x', attend_mode: 'inform' });
    await box.setChecked(false);
    expect(last(wrapper).attend_mode).toBe('');
  });

  it('los pasos del precio y la despedida (con sus renglones) se guardan', async () => {
    const offers = mount({}, 'offers').find('[data-test="offer-steps"]');
    expect(offers.element.value).toBe('');
    const wrapper = mount({}, 'farewell');
    await wrapper.find('[data-test="farewell"]').setValue('Gracias.\n\nAdiós.');
    expect(last(wrapper).farewell_message).toBe('Gracias.\n\nAdiós.');
  });
});
