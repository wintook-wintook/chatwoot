import { shallowMount } from '@vue/test-utils';
import AttendHours from './AttendHours.vue';

// 2026-12-09: con escalamiento en la bandeja, ese manda sobre el plazo del agente.
const INBOXES = [
  {
    id: 1,
    name: 'WhatsApp',
    auto_assignment_config: {
      escalation: { enabled: true, level1_minutes: 10, level2_minutes: 30 },
    },
  },
  { id: 2, name: 'Chat web', auto_assignment_config: {} },
];

const mountHours = inboxIds =>
  shallowMount(AttendHours, {
    propsData: { value: 1, inboxIds },
    mocks: {
      $t: (key, params) => (params ? `${key}|${JSON.stringify(params)}` : key),
      $route: { params: { accountId: 1 } },
      $store: { getters: { 'inboxes/getInboxes': INBOXES } },
    },
  });

describe('AttendHours', () => {
  it('todas sus bandejas con escalamiento: sin combo, dice que lo maneja la bandeja', () => {
    const wrapper = mountHours([1]);
    expect(wrapper.find('[data-test="attend-hours"]').exists()).toBe(false);
    const note = wrapper.find('[data-test="attend-by-inbox"]');
    expect(note.text()).toContain('"one":10');
    expect(note.find('a').attributes('href')).toContain(
      'accounts/1/settings/inboxes/1'
    );
  });

  it('solo algunas: combo para las demás y aviso de la que escala', async () => {
    const wrapper = mountHours([1, 2]);
    expect(wrapper.findAll('[data-test="attend-by-inbox"]').length).toBe(1);
    await wrapper.find('[data-test="attend-hours"]').setValue('4');
    expect(wrapper.emitted('input')[0]).toEqual([4]);
  });

  it('sin escalamiento: el combo de siempre', () => {
    const wrapper = mountHours([2]);
    expect(wrapper.find('[data-test="attend-hours"]').exists()).toBe(true);
    expect(wrapper.find('[data-test="attend-by-inbox"]').exists()).toBe(false);
  });
});
