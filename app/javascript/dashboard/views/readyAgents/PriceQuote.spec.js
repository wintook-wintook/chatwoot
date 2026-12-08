import { shallowMount } from '@vue/test-utils';
import PriceQuote, { flowOf, settingsFor } from './PriceQuote.vue';

// 2026-12-08: «Precios y cotización»: una sola elección que no se puede contradecir.
const base = { price_source: 'catalog', quote: { mode: 'draft' } };

describe('PriceQuote', () => {
  it('cada elección deja el precio, la cotización y «su cotización» como los lee el motor', () => {
    const quote = settingsFor({ ...base, price_flow: 'quote' }, true);
    expect(quote).toMatchObject({
      price_mode: 'always',
      quote: { mode: 'draft', cart: true },
    });
    const send = settingsFor(
      { ...base, price_flow: 'asked', quote: { mode: 'send' } },
      true
    );
    expect(send).toMatchObject({
      price_mode: 'asked',
      quote: { mode: 'send', cart: true },
    });
    const advisor = settingsFor({ ...base, price_flow: 'advisor' }, true);
    expect(advisor).toMatchObject({
      price_mode: 'advisor',
      quote: { mode: 'draft', cart: false },
    });
    const none = settingsFor({ ...base, price_flow: 'none' }, true);
    expect(none.quote).toMatchObject({ mode: 'off', cart: false });
  });

  it('sin Catálogo da el precio de su fuente, pero la cotización la hace el asesor', () => {
    const sheet = settingsFor(
      { price_source: 'google_sheet:3', price_flow: 'quote', quote: {} },
      false
    );
    expect(sheet).toMatchObject({
      price_mode: 'always',
      quote: { mode: 'off', cart: false },
    });
    expect(
      settingsFor({ price_source: 'none', price_flow: 'quote' }, true)
        .price_flow
    ).toBe('none');
  });

  it('los agentes de antes quedan con la elección que corresponde', () => {
    expect(flowOf({ price_mode: 'advisor', quote: { mode: 'off' } })).toBe(
      'none'
    );
    expect(flowOf({ price_mode: 'advisor', quote: { mode: 'draft' } })).toBe(
      'advisor'
    );
    expect(flowOf({ price_mode: 'asked' })).toBe('asked');
    expect(flowOf({ price_source: 'none' })).toBe('none');
    expect(flowOf({})).toBe('quote');
  });

  it('sin Catálogo no ofrece armar la cotización en el chat', () => {
    const wrapper = shallowMount(PriceQuote, {
      propsData: {
        value: { price_source: 'canned', price_flow: 'quote', quote: {} },
        hasCatalog: false,
      },
      mocks: { $t: key => key },
    });
    expect(wrapper.vm.flows).toEqual(['quote', 'asked', 'none']);
    expect(wrapper.find('[data-test="quote-follow"]').exists()).toBe(false);
  });

  it('con cotización enseña su seguimiento en una línea y lleva a Seguimiento', async () => {
    const wrapper = shallowMount(PriceQuote, {
      propsData: {
        value: {
          price_source: 'catalog',
          price_flow: 'quote',
          quote: { mode: 'draft', follow_days: 5 },
        },
        hasCatalog: true,
      },
      mocks: { $t: (key, p) => `${key}${p ? JSON.stringify(p) : ''}` },
    });
    const line = wrapper.find('[data-test="quote-follow-line"]');
    expect(line.text()).toContain('{"days":5}');
    await line.find('button').trigger('click');
    expect(wrapper.emitted().goFollow).toBeTruthy();
  });
});
