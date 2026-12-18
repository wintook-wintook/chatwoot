import { shallowMount } from '@vue/test-utils';
import InfoTip from './InfoTip.vue';

describe('InfoTip', () => {
  it('es un botón con la explicación (para el mouse y para quien lee la pantalla)', () => {
    const wrapper = shallowMount(InfoTip, {
      propsData: { text: 'Lo que ve en la bandeja junto al asunto' },
      directives: { tooltip: {} },
      stubs: { 'fluent-icon': true },
    });
    const button = wrapper.find('[data-test="info-tip"]');
    expect(button.attributes('type')).toBe('button');
    expect(button.attributes('aria-label')).toBe(
      'Lo que ve en la bandeja junto al asunto'
    );
  });
});
