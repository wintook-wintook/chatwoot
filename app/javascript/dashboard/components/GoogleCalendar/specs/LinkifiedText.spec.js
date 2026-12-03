import { shallowMount } from '@vue/test-utils';
import LinkifiedText, { linkParts } from '../LinkifiedText.vue';

// 2026-12-02 — descripción de solo lectura con ligas clicables.
describe('LinkifiedText', () => {
  it('separa el texto y las ligas (sin el punto final)', () => {
    expect(linkParts('Ver https://x.com/a. y www.y.com')).toEqual([
      { text: 'Ver ' },
      { text: 'https://x.com/a', href: 'https://x.com/a' },
      { text: '. y ' },
      { text: 'www.y.com', href: 'https://www.y.com' },
    ]);
    expect(linkParts('')).toEqual([]);
  });

  it('pinta las ligas como <a> y no interpreta HTML', () => {
    const wrapper = shallowMount(LinkifiedText, {
      propsData: { text: '<b>hola</b> https://x.com' },
    });
    const link = wrapper.find('a');
    expect(link.attributes('href')).toBe('https://x.com');
    expect(link.attributes('target')).toBe('_blank');
    expect(wrapper.find('b').exists()).toBe(false);
    expect(wrapper.text()).toContain('<b>hola</b>');
  });
});
