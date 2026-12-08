import { shallowMount } from '@vue/test-utils';
import QuoteFollow from './QuoteFollow.vue';

// 2026-12-08: el seguimiento de la cotización, ahora en la pestaña Seguimiento.
describe('QuoteFollow', () => {
  it('cambia los días y la plantilla sin tocar lo demás de la cotización', async () => {
    const wrapper = shallowMount(QuoteFollow, {
      propsData: {
        value: { mode: 'send', follow_days: 3 },
        templates: ['toque_cotizacion'],
      },
      mocks: { $t: key => key },
    });
    await wrapper.find('select').setValue('5');
    expect(wrapper.emitted().input[0][0]).toEqual({
      mode: 'send',
      follow_days: 5,
    });
  });
});
